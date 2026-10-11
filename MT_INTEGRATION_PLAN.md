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

## 2a. Step 1 result (measured 2026-10-10)

Setup: `dev` f0bedecc + the frame recorder (303467ca, conflict resolved for the legacy
`mt_Thread` loop; its sync time is recorded as `join`), built in the worktree
`B:\zone-engine-devbench` -> `bin\AnomalyVulkanAVX2_devbench.exe`, vs this branch. Identical
settings: every `r__vk_*_test` bridge off, `r__vk_post_host 0`, `r4_hdr10_on 0`. Pinned bunker
save, 3 interleaved pairs x 60 s (`Invoke-FrametimeTest -Exe`).

**2560x1440:**

| | dev | MT branch |
|---|---|---|
| avg fps | 26.3 | 25.9 |
| 1% low fps | 16.7 | 20.0 (+20%) |
| main-thread CPU / frame | 18.0 ms | 14.1 ms (-3.9 ms) |
| FrameMove | 6.8 ms | 2.5 ms |
| render span (CPU inside it) | 31.2 ms (11.3) | 36.1 ms (11.6) |

MT moves ~4 ms of game update off the main thread and clearly smooths the lows, but the
average is unchanged: the main thread spends ~20-25 ms of every frame waiting inside render.

**Why** (found with new recorder columns: `occq_ms`, `qsync_ms`, per-phase `ph_*` laps):
- Not the occlusion-query spin (0.01 ms), not the r2_qsync sync point (disabled), not the
  keyed mutexes (0.1 ms), not the skinned-mesh diagnostic.
- It is all in phase 0 (`render_main` + the GPU work issued right after: sky motion vectors,
  terrain prepass). Traversal + captures take only 0.3 ms.
- At 1280x720 the same scene runs 51 fps (2x), phase 0 drops from 20.8 to 3.9 ms, and
  main-thread CPU stays ~13 ms. So at 1440p the bunker is **GPU-bound**, and the "wait" is
  D3D11 driver back-pressure. nvidia-smi's ~75% utilisation understates GPU load here.

> **Correction (same day): the numbers above were all taken with the D3D11 debug layer on.**
> `B:\STALKER-ZONE\commandline.txt` contains `--vk-dbg`, which in R5VK enables
> `D3D11_CREATE_DEVICE_DEBUG` and Vulkan validation; the engine appends it to every launch.
> Its overhead tripled render-span CPU. The perf harness now strips it for the run
> (`Use-ZoneUserLtx -StripDebugArgs`; `-KeepDebugArgs` to opt out). Clean numbers follow and
> replace the table above.

**Clean re-measure (no debug layers), same settings, 2 interleaved pairs x 40 s:**

| | 1440p dev | 1440p MT | 720p dev | 720p MT |
|---|---|---|---|---|
| avg fps | 30.0 | 29.9 | 73.6 (63.8-75) | 58.7 (57-70) |
| 1% low fps | 16.6 | 18.7 | 39.7 | 35.0 |
| main-thread CPU | 11.0 ms | 7.9 ms | 7.8 ms | 7.8 ms |
| FrameMove | 6.1 ms | 2.6 ms | 3.6 ms | 2.2 ms |
| render span (CPU in it) | 27.3 (5.1) | 30.9 (5.4) | 10.0 (4.3) | 14.8 (5.7) |

For reference, the pure D3D11 build of this branch does 100 fps at 720p (main CPU 6.8 ms),
and R5VK MT with `--vk-dbg` did 50.

**What the 720p spread is** (found with the per-phase CPU columns `pc_*` and the new
`/sample` main-thread stack sampler, phase-filtered):
- Both builds spend ~60% of the main thread **blocked in the NVIDIA D3D11 driver** at
  dynamic-buffer Maps: the detail-grass constant buffer (`CDetailManager::hw_Render_dump ->
  dx10ConstantBuffer::Flush`, with the driver allocating rename memory), the sky
  `_IndexStream::Lock`, and `ImGui_ImplDX11_RenderDrawData`. R5VK's D3D11 device never
  `Present`s, so the driver throttles at whichever Map hits its discard-rename or queue
  limit. Where it lands decides which phase looks slow.
- Sessions are **bimodal on both builds**: either a ~2.5 ms wait in the HUD/UI phase (ImGui's
  Map) or none. Dev showed 73 and 64 fps sessions; MT showed 57-60, plus 66 and 70.
  Phase-filtered profiles of dev and MT in matched sessions are essentially identical.
- MT's light-visibility phase (the detail render) measures ~2 ms more wall time in bench
  sessions, and the same under the sampler. It's the same driver wait, not MT work.

**Conclusion:** the MT dispatch has no measurable CPU cost; `mt_serial` A/B in one session:
MT 51.0 vs serial 49.3 fps with lows 42.9 vs 31.8 (taken with `--vk-dbg`; direction
consistent). MT reliably cuts FrameMove (3.6 -> 2.2 ms at 720p, 6.1 -> 2.6 ms at 1440p) and
improves 1440p lows. Average fps on the bunker is set by the GPU and the D3D11 driver's
throttling, which is a native-VK matter (no D3D11 device = no rename throttling), not MT's.
Proceeding with step 2.

**NPC-heavy pinned save `zone-harness-npc`** (2026-10-10): the bunker save plus 24 spawned
mercenary-faction stalkers, 68 stalkers / 22 monsters online. Made through the debug API
(`alife_create` near the actor, then `save`). Use `-SaveName zone-harness-npc`.
- Same session, 720p, `mt_serial` A/B: MT 58.7 vs serial 47.7 fps, 1% lows 44 vs 28.5,
  main-thread CPU 10.0 vs 15.1 ms.
- Cross-session vs dev: too noisy to rank (dev alone 53.5-66 fps, MT 48-52). MT
  consistently cuts FrameMove (7.4-8.6 -> 3.5-3.9 ms) and main-thread CPU (~-1.5 ms).
- MT shows +1-2 ms main-thread CPU in the light-vis phase: the detail-grass draw, i.e.
  the driver's constant-buffer flush work (sampled), when the GameThread runs alongside.
- **Tried and reverted:** moving Details MT_CALC / HOM MT_RENDER from seqParallel
  (GameThread) to seqParallelRender (pre-render task), as upstream does. Same-session
  A/B with a temporary switch: legacy placement 63.9 vs pre-render 59.9 fps, grass-phase
  CPU 1.66 vs 2.23 ms. Keep the legacy placement.

## 3. Remaining work, in order

1. ~~**Measure before building more.**~~ **DONE 2026-10-10**, see 2a. `tools/harness/Invoke-FrametimeTest.ps1` on `dev`
   (f0bedecc) vs this branch, both with the bridged `r__vk_*_test` passes off, on the
   pinned real save. The recorder isn't on `dev`: cherry-pick 303467ca + c6369d5d into a
   throwaway worktree build. There's no runtime switch for the MT dispatch
   (`mt_Scheduler`/`mt_calc_bones` aren't console commands), so a build A/B is the only
   comparison. If MT shows no gain on a CPU-bound real level, find out why before
   porting more of it.
2. **Main-view lists GMBase captured but nothing drew: FIXED 2026-10-10.** Emissive,
   distortion, wallmark and water lists, static and dynamic, were never rendered or cleared.
   Measured in the bunker: the dynamic emissive and distortion lists grew by about 10 and 4
   items per frame (11,293 / 4,487 after a minute), so the main view's emissive and
   distortion geometry was missing. The combine distortion pass was also gated on the
   *legacy* map sizes. Fix:
   - `CDSGraphManager::r_dsgraph_render_emissive/_wmarks/_distort/_water_ssr/_water`,
     mirroring this fork's legacy bodies, with static and dynamic merged before one sort to
     keep the legacy single-map order.
   - Same-named `CRender` wrappers (r4.h) that draw legacy, then GMBase, at every existing
     call site.
   - `distort_count()` for the combine gate.
   - A per-frame `GMBase.RGraph` reset before the main calc. Emissive carries over, as the
     legacy `mapEmissive` did for `render_forward`'s priority-1 capture.
   - Particles back in the strict-sorted list (legacy behaviour; upstream drew them in
     state order).

   Leftovers per frame are now 0, except 5 carried emissive items.
3. **Traversals off `R_dsgraph_structure`: DONE for all captures (2026-10-10).** Every
   R4/R5VK capture now runs on CDSGraphManager by default:

   | Capture | Manager | Commit | Fallback |
   |---|---|---|---|
   | Main view | GMBase | 69cd220e | - |
   | Rain | GMRainWet | 5ed4dbbb | - |
   | Shadowed lights | GMShadow | db0543ce | `r__mt_light_gm 0` |
   | Sun cascades | GMShadow | 285c1ff8 | `r__mt_sun_gm 0` |
   | Old sun / sun-near | GMShadow | d191bee7 | `r__mt_sun_gm 0` |
   | r2_zfill pre-pass | GMZFill | 3673b2d6 | `r__mt_zfill_gm 0` |

   Each switch was verified with a paused same-session A/B, bit-identical (0.00), in the
   relevant scene. The HUD capture moved too (engine 9bcc2bb0): GMHud, `r__mt_hud_gm`.
   All declared CDSGraphManager HUD methods are now implemented (capture_hud, render_hud,
   hud_ui, cam_ui, sorted_hud, ScopeSorted); the unused capture_lights declaration was
   removed. Paused A/B with an HCO-sight weapon in hand is bit-identical; a log showed
   GMHud holding the HUD items with the legacy maps empty.

   Correctness bugs found on the way, all fixed:
   - GMBase lists never rendered (d358109a)
   - GMBase ignored r_pmask, so translucent / priority-1 geometry was drawn twice and
     priority-0 was re-captured (cccad41d)
   - HUD strict-sorted items (sight glass) never rendered, and the list leaked (6c8bb293)
   - GMRainWet lists never reset (2331c93f)
   - manager portal classification used the camera position for light / rain traversals
     (db0543ce)
   - receivers for the old sun (5b62e4e1), landscape prepass (7c2c0377), R_LOD
     (ae46b53e)

   A per-frame audit of every legacy and GMBase list shows all empty at frame start,
   except 5 emissive items carried over by design. Original note: Still on the legacy class:
   HUD, wallmarks, distortion, water, emissive, scope-sorted and strict-sorted
   rendering (upstream's versions depend on `CHudInitializer`, which this fork doesn't
   have — port or adapt it), and the whole PHASE_SMAP pass.
4. **Per-light managers for shadows. DEFERRED 2026-10-10.** Upstream's gain here is
   caching each light's *static* capture: re-captured only for the first 32 frames after the
   light moves, then reused with `_clear=false`. Upstream's captures are sequential, not
   parallel. In this fork that cache would be lossy, because the manager's SSA (discard +
   LOD) is computed from the camera position (`CDSGM_CalcSSA`, same as legacy). A frozen
   capture keeps decisions made from an old camera spot: small casters discarded then stay
   missing from that light's shadow as you approach. Recapturing on camera movement removes
   most of the gain, and the whole light phase is ~0.45 ms main-thread CPU on the bunker
   (`pc_lights`). Revisit only if a light-heavy scene shows the light phase dominating. Measured on the NPC save with the /sample
   profiler: the lights phase is 7% of main-thread time, and light static capture is 2.5%
   of that, ~0.2% of the frame (~0.03 ms). That is the ceiling of what the cache could
   save. The
   GMLight port would then need a light-relative (or camera-invalidated) static cache, and
   the translucent static sorted list must not be cleared (upstream's `render_sorted`
   clears it, so cached sorted casters would vanish after one frame). Steps 3 and 5 are
   structural only, with no measured benefit; also deferred.
   Original note: Upstream gives each shadow-casting light its own
   `CDSGraphManager` (`GMLight` in `light.h`, `GMCascade` in `r_sun_cascades.h`); `GMBase`
   is masked for the main view only (`fl_shmap=false`). Port those so PHASE_SMAP leaves
   `PortalTraverser`. Check upstream for whether per-light captures run in parallel —
   that is likely where much of the MT render gain is, but it hasn't been verified here.
5. **Remove `CPortalTraverser` from R4/R5VK: DONE 2026-10-10** (engine, after 9bcc2bb0): the `r__mt_*_gm` fallbacks and their legacy branches are removed; `git revert` of that one commit restores them. R1-R3 still use PortalTraverser (shared code). Previous note: In R4/R5VK it is now
   reached only through the `r__mt_light_gm / r__mt_sun_gm / r__mt_zfill_gm 0` fallbacks.
   Removing them (and the legacy subspace path) is a one-way step; do it after the new
   defaults have had real play time. The legacy graph itself stays: it holds the HUD
   capture and is the base of CRender (shared with R1-R3). Original note:
   **Remove `CPortalTraverser` and the legacy graph** for R4/R5VK once nothing uses them
   (767a209d counted 52 `PortalTraverser` call sites across 11 files at the start).
6. ~~**Re-hook the native-VK dynamic/skinned draw.**~~ **DONE 2026-10-10** (engine, after 7c2c0377): `CDSGM_vk_dynamic_item()` in the manager loop, plus the missing per-item `RCache.LOD.set_LOD` (tessellation factor). D3D11 output bit-identical with r__vk_skin_test on. Original note: Its only call site is the legacy
   `mapMatrix_Render`; `CDSGraphManager`'s dynamic render loop has no equivalent, so
   the native skinned path isn't reached in the main view any more
   (`E_NATIVE_VK_ROADMAP.md` §7.10.4). Re-derive it against the RenderQueue loop rather
   than relocating the old code.
7. **Rest of upstream's MT: INVENTORIED 2026-10-10.**
   Upstream all-in-one-vs2022-wpo-mt @7b79d2be is 2212 commits (1660 non-merge, 1039 files)
   ahead of all-in-one-vs2022-wpo (merge base 9b491ffb, 2026-09-12); the base branch has
   nothing the MT branch lacks. Much of it is unrelated feature work: UI (134 xrGame/ui
   files), AI, gamedata scripts, 3rd-party bumps. Method: a blobless clone in scratch
   (no remote added to the fork); commit subjects grouped by theme; fork grepped for each
   theme's identifiers. Threading themes not in this fork:

   | Theme | Upstream (commits / files) | In fork? | Value / note |
   |---|---|---|---|
   | Scheduler: RT objects on main, non-RT on a task group, `scheduler_batch_size`, `mt_SchedulerRT` (f7647919, ac076e5e, 7c4c1702) | 19 / 22 | split only (UpdateInit/RT/Deferred/Finalize); no batch size, no task group | CPU, NPC-heavy levels. The bunker can't measure it; needs an NPC-heavy pinned save |
   | Destroy-queue deferral under mt_scheduler (158e5bd1, 683a9b01 setForceDestroy, 82e01469, be67b9bd) | 4 / ~6 | no | Fork's destroy runs in FrameMove (main, between GameThread joins). Audited: safe as is. Only needed with a task-group scheduler |
   | ParticlesAsyncManager: particle updates moved to PreRenderPostTransformsThread | 56 / 532 (incl. refactors) | no (fork: scheduler-driven OnFrame + fa2a4d22 race fixes) | Large. Upstream's structural answer to the races fixed here by hand |
   | Feel_Vision MT (f936f13e and follow-ups) | 11 / 16 | no | AI vision raycasts off main; CPU in NPC-heavy scenes |
   | Async CFORM build at load (faefc78a, "publish CFORM arrays before the async tree build") | 2 / 7 | no | Load time |
   | Sound: positions update in seqParallel, other sound MT | 45 / 62 | no | Small CPU |
   | Parallel Lua GC (several follow-ups) | 21 / 11 | partially (GameThread hook ported, `psLua_ParallelGC` off, not bound to a level) | Stutter; needs the GC64 / Lua-load soak noted in EngineThreading.cpp |
   | Physics commander thread toggle `mt_ph_commander` | 9 / 17 | no | Default off upstream |
   | MT HOM (re-enabled), `remove_from_seq_parallel` | 9 / 13 | no MT HOM | Small |
   | Resource manager: CreateGeom lock (fdf4e5e6), DX11 texture eviction, async loads | 35 / 51 | lock: "Stage A" covers _Create*; rest no | Memory/stutter |
   | Containers: xr_concurrent_vector, xr_atomic_list (UI window list), xr_parallel_sort | many | no | Support for the above |
   | Misc threads: stat_memory_async, Discord presence thread, log flush thread, thread_spawn_ex | few | no | Small |

   None of these is required for correctness of what is ported. Measured on the NPC-heavy
   save (zone-harness-npc, 68 stalkers): the GameThread, which runs the deferred scheduler
   and with it Feel_Vision and NPC updates, finishes well before the main thread needs it.
   `join_ms` is 0.3 ms per frame, and FrameMove on main is 3.5-3.9 ms. Spreading its work
   over a task group (scheduler batches) or a separate Feel_Vision task would shorten a
   path that is not critical, so neither is worth porting now. Revisit if `join_ms` grows
   (e.g. much larger populations). Original note: the narrower resource-manager items deferred in
   "Stage A" (async texture loads, atomic refcounts), and anything else on the upstream
   branch not yet assessed — diff upstream against this fork's merge base and list it
   here before starting.
8. **Merge to `dev`** (see §6).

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
  DX12 (R5) target: same missing sources, plus a pre-existing device-reset crash (ResizeBuffers
  with 11on12 wrappers still alive); both FIXED 2026-10-11, smoke-tested on the pinned save.
- ~~Particle action-list race~~ **FIXED 2026-10-10** (engine 5681a6fc): `R_ASSERT(!m_bLocked)`
  in `ParticleActions::lock` from `CParticlesObject::shedule_Update` on the game thread (~1 in
  3 bunker soaks). Ported upstream's scheme: bool lock removed, SRW-locked effect/action
  vectors, in-flight Play/Stop counter gating action-list create/destroy. 5/5 soaks clean.
  Not ported: upstream's refcounted effects and `ParticleEffect::mParticleRemoveCS` (a
  non-deferred StopEffect zeroing `p_count` while Update runs is still unguarded).
- ~~Particle OnFrame race (crash in `CParticleGroup::SItem::OnFrame`)~~ **FIXED 2026-10-10**
  (engine fa2a4d22): `shedule_Update` (GameThread) and `renderable_Render` (main) both
  stepped the same particle visual. CAS claim of `dwLastTime`, per-group `onframe_lock`
  (also taken by the dsgraph walks), and off-main-thread `model_Delete` always queued.
  Seen on the pure D3D11 build; 2 x 60 s clean after.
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
