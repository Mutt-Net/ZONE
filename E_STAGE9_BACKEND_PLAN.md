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

## Status

**2026-10-12: M1 reached (engine 0ffed586).** Real save from startup, defaults: D3D11 draws per frame
53.8 -> 0.3 (`vk_d3d_census`; the remainder is load-screen frames before the first native frame).
Steps (all exact vs D3D11 under --vk-dbg, 0 validation errors, on bunker-with-weapon + Yantar):
- census of D3D11 draws by shader pair (bdb18463);
- `VkContextProxy`: HW.pContext is a generated proxy (131 methods); GPU-work calls report the
  resources they touch, an open native session that recorded work against one closes first;
  RCache draws go to HW.pContextRaw, so the proxy also sees non-RCache draws (ImGui);
- one forward session across phase_combine (`r__vk_combine_span`); sunshafts / bloom / luminance /
  depth_downs / combine_volumetric replay natively;
- late first-touch sync: a session that starts using a resource after more D3D11 work signals
  again (the intermittent dark-frame bug, likely also the old sunshafts bug);
- pointer-keyed native caches purged on pass / VS / declaration delete;
- native UI to frame end; native light occlusion queries (`r__vk_occq`);
- triangle / line strips and line lists; colour-only sessions (sky motion vectors); missing
  shaders -> stub_default; unbound slots read what D3D11 has bound (or zeros).

Frame time: neutral (the per-session round trips remain; M2 removes them).

**Next: M2.** D3D11 still executes the direct GPU ops (clears, copies, mips, resolves, dispatch,
texture updates) between native sessions, and each one that touches a session resource splits the
session. Count them per frame through the proxy, then give the common ones native implementations
recorded into the open session.

**2026-10-12: M2 step 1 (engine 6a056a6e).** `vk_op_census` counts D3D11 GPU ops per frame. Clears and
copies of importable targets inside an open forward session are recorded natively
(`r__vk_native_ops`): real save 6 clears + 4 copies per frame native, no session splits left;
~+5% fps at Yantar (drifting ABAB). Still D3D11 per frame: ~16 depth clears, ~7 colour clears,
~1 copy outside sessions, and the interop work of the sessions themselves. ~34 timeline values
per frame = ~17 D3D11<->VK round trips (G-buffer frame, shadows, island, G-buffer reopen, 3
forward sessions, UI, post host). Next: merge sessions toward one native recording per frame:
the session types differ only in targets and close-time exports, so a frame-long recording that
imports / exports per resource on demand is the target shape (and the precondition for M3).

**2026-10-12: M2 steps 2-4 (engine 57deaaf5).**
- Lazy depth-stencil export (`r__vk_lazy_ds`, 378602f0): sessions owe D3D11 the depth-stencil
  instead of rewriting it at close; performed only when D3D11 touches it. 3 stencil exports per
  frame -> 0 (the frame-start clear drops the owed one).
- **Command-buffer leak fixed (de51f108)**: the per-frame native pools never freed their command
  buffers, so every reset got slower (native render CPU +1 ms per ~500 frames; 58 -> 39 fps in two
  minutes on a paused frame). All earlier native frame-time numbers drift with session length.
  After: flat. Uncapped Yantar 720p: native ~74 fps = D3D11 ~73 fps (both GPU-bound; native render
  CPU ~9.6 ms vs D3D11 ~4 ms).
- Native G-buffer seed (`r__vk_gb_seed_native`, 57deaaf5): the hand-off into the D3D11 G-buffer
  targets is a native pass; the bridge copies are skipped; both seeds per frame native on the real
  save. +1.4..2.9% fps at 1440p. One depth export per frame remains: 3D scopes copy the base depth
  to rt_tempzb after the G-buffer (D3D11 reticle pass).
- Harness: `--no-eco-pause` (paused performance runs were capped at the refresh rate).

Next: the scope reticle (phase_3DSSReticle) native removes the last per-frame depth export; then
the remaining interop per frame is the shadow-map composites, the island accumulator composite
and the UI copy - after those, D3D11 does no per-frame GPU work except clears (M2 done).

**2026-10-13: M2 steps 5-6 (engine 1b606929).**
- Depth shadow (eab3ae9b): D3D11 copying the owed depth-stencil (3D scopes -> rt_tempzb) is done
  natively into a private D24S8 that replays sample; exported to D3D11 only if D3D11 reads it.
  Depth-stencil exports performed per frame on the real save: 0.
- Native island composite (1b606929): the accumulator / volumetric add into the D3D11 targets is a
  native pass; D3D11 runs nothing at the island's end. Native ops together (clears, copies, shadow,
  composite): Yantar 1440p 61.2 vs 54.9-58.1 fps.

Left per frame in D3D11 (real save): ~15 depth clears + ~7 colour clears outside sessions, ~1 copy,
the UI copy in/out of the keyed-mutex offline target (needs the present path on the fence instead
of the keyed mutex), ~1.5 draws (load frames). Timeline values ~37 / frame, most of them native-only
submits (15 shadow-cascade flushes).

**2026-10-13: M2 done, M3 started (engine 7b948b6d).**
- e72f241f: the offline RT (present / post host / FSR2 input) is fence-shared instead of keyed-mutex
  shared (HW.m_vkOfflineFenced; --vk-offline-keyedmutex keeps the old path); the UI renders straight
  into it (two full-screen copies per frame gone). Frame time neutral.
- 8fd6027c: D3D11 shadow-map clears (~15 / frame) deferred until D3D11 uses the map: never, with
  native shadows. D3D11's remaining per-frame GPU work: ~5 small colour clears outside sessions.
- 7b948b6d (M3): replayed draws sample adopted textures (one allocation shared by both APIs) instead
  of a read-back private copy.

### M3 analysis: identity

The engine and the native back end identify every resource by its D3D11 object: RCache keeps RTV /
DSV / SRV pointers, CTexture::surface_get(), SGeometry's ID3DBuffers, SPass's shader and state
objects; every native cache is keyed by them. So "Vulkan creates the resource" cannot simply skip
the D3D11 object. What that means per resource kind:
- Render targets: already one allocation (D3D11 creates them shared, Vulkan imports). The D3D11
  object is effectively the handle. Removing it needs a handle type in CRT / RCache (M5 work).
- Textures: adopted textures are one shared allocation. Non-shareable formats (BC5/6H/7) and
  cubemaps are still duplicated (static copies / file loads).
- Buffers: D3D11 buffers cannot be shared (NT handles are textures-only), so static VB / IB are
  duplicated and the native copy is made by a D3D11 staging read-back on first use (a CPU stall).
  Next M3 step: create the native buffer at load from the same initial data (no read-back).
- Shaders / states: FXC + D3D11 objects exist because D3D11 can still draw (load frames, declines);
  once D3D11 draws are provably zero they can be created on first D3D11 use only.
The full removal of D3D11 (M5) needs a backend-neutral handle in place of the ID3D11* fields
(CTexture, CRT, SGeometry, SVS/SPS, state cache) - a mechanical but large change across ~630
direct uses; M3/M4 shrink what D3D11 actually allocates and runs until those handles are only
identities.

**2026-10-18: M3 buffers / shaders, handles H1-H3 (engine cbad64f1).**
- 654e9ced: native VB / IB created with the D3D11 ones from the same initial data (no read-back;
  5 read-backs left, buffers created without data). 0c6a5ba7: SPIR-V for the replay compiled on
  background workers (0 waits on the save).
- Handles plan: the engine keeps holding `ID3D11*` pointers, but they may be objects the back end
  implements. H1 (c226d80f): HW.pDevice is a generated device proxy (VkDeviceProxy). H2 (73df1842):
  both proxies pass every object argument through `vk_unwrap`; a virtual object is recognised by
  its vtable and materialized into a real one only when D3D11 is handed it. H3 (cbad64f1, opt-in
  `r__vk_virtual_buffers 1`, read at load): static VB / IB are VirtualBuffers backed by the native
  copy - 998 on the save, 2 materialized. RCache now binds VB / IB to D3D11 only before a D3D11 draw.
- 7da40ff7: `xrMemory::mem_usage` raced background allocators (`_heapwalk` unlocked) - the load
  crash / hang seen twice today; fixed with HeapLock.
- H3 perf: no measurable cost in uncontended sessions; GPU Process Memory total committed -795 MB
  (with H4 on). Still opt-in until a clean fps comparison (the machine's iCUE renderer makes sessions
  bimodal).

**2026-10-18: H4, virtual textures (engine 6d8ecb5e, on by default).**
- Static textures in formats D3D11 cannot share (BC4/5/6H/7) are VirtualTexture2D / VirtualSRV
  objects that keep only their DDS file and LOD skip (the loaders set a VkTextureSourceScope around
  DDSNative_Load2D, sync and streaming). A native image is made from the file when a native pass
  first samples one; D3D11 gets a real texture from the file only if handed one (0 on the save).
- Yantar: ~1000 virtual (3.9 GB of texture data), ~140 with a native image (~610 MB), G-buffer
  file copies 123 -> 5. Total committed GPU memory 10811 -> 6886 MB (8 GB card, was oversubscribed).
- A first cut (3853f1e7) gave every virtual texture a native image at creation: Vulkan images are
  committed and resident, so it cost memory. Measure with the "GPU Process Memory" Total Committed
  counter: DXGI CurrentUsage / nvidia-smi report residency and showed the opposite.
- 4b78f970: mode 2 (default) makes every block-compressed DDS texture virtual, shareable formats
  too (adoption no longer needed for them). Yantar: ~4100 virtual (7.8 GB of data), ~970 with a
  native image (3 GB), 10 materialized for D3D11. Total committed 5076 MB; 78.5 vs 75.0 fps.
- H3 (virtual buffers) measured again in clean sessions: -5% fps (80.6 / 78.3 vs 85.5 / 82.6) for
  -126..-390 MB committed. Stays off; the CPU cost is not yet explained.
- Left on the texture side: uncompressed / cube textures through D3DX (small), render targets
  (already shared). Next: shaders / states (M4).

**2026-10-18/19: M4 (engine bd34ab3a, complete).**
- be4427bc: virtual shaders (`r__vk_virtual_shaders`, default 1): VS / PS / GS are VirtualShader
  objects holding their DXBC; RCache binds shaders to D3D11 only before a D3D11 draw
  (`vk_apply_shaders`). Yantar: 396 shaders, 10 ever created in D3D11. Exact.
- 1a7a635a: SPIR-V disk cache (`shaders_cache\r5vk_spv`, keyed by source / defines / flags / DXC
  version, includes checked by CRC): a warm launch compiles 0 of ~340 shaders.
- Main-thread sampling profiler (scratchpad sampler.py: SuspendThread + StackWalk64 + dbghelp,
  line-level caller attribution) on paused Yantar: ~35% of the main thread is inside the Vulkan
  driver; the rest of the native path was per-draw D3D11 API traffic and allocation.
- b1714ca1: native draws read StateManager's descriptions (`vk_resolve`) instead of Apply + D3D11
  getters; replay_bind's vectors kept across draws; render-target shareability cached per frame;
  visual dynamic_casts memoized per vtable. eda1c807: redundant pipeline / descriptor-set binds
  filtered per command buffer. Together Yantar 80-81 -> 85.7 fps, render CPU 9.2 -> 8.4 ms; all
  exact (--vk-dbg, temporary A/B cvars).
- b7c902a4: island / forward draws submitted in groups of 32, not 4 (82 -> 91 fps at Yantar).
- f90d4ed8: a static texture's resolved native view kept on the CTexture (no per-draw GetDesc /
  name lookup).
- 14f0f0ba: replayed draws share rendering instances: island / forward draws continue the open
  instance when no barrier is needed; G-buffer replays sampling only static textures record inside
  the G-buffer's own instance (94 -> 104 fps).
- 09179587: samplers without D3D11 on the native path: SSManager records what RCache binds and
  gives D3D11 its samplers only before a D3D11 draw; replays map the state handle to a VkSampler.
- Yantar 1440p paused, same spot, this stretch: ~80 -> ~107 fps, main-thread render CPU 9.2 ->
  6.7 ms. Every step --vk-dbg exact (temporary A/B cvars, removed), 0 validation errors, real save
  alive (and 0 errors from startup under --vk-dbg).
- f75aa6d2: replayed draws reuse descriptor sets: uniform blocks are dynamic (ring offset bound with
  the set), sets kept per frame by content (void on pool reset / any view or sampler destroyed);
  contiguous constant members copied in one memcpy; non-static textures remembered. 80% of sets
  reused on the save; render CPU 6.38 -> 6.27 ms from the cache alone (bigger under --vk-dbg:
  +6-8%). Exact, 0 validation errors.
- bd34ab3a: the rest of M4.
  - Virtual state objects (`r__vk_virtual_states`, default 1): blend / depth-stencil / rasterizer /
    sampler states keep their description; Yantar 54 created, 16 ever made real for D3D11.
  - D3D11 draw adapter (vkD3D11Adapter): the ~1 D3D11 draw per frame left (HUD / UI stubs, video,
    load screens) binds the shader's own D3D11 bindings, filled by name from the engine's constant
    buffers and texture / sampler slots. RCache stops sending D3D11 VS / PS / GS constant buffers,
    views and samplers; engine constant buffers get a D3D11 buffer only on demand. Exact against the
    old binding in a same-session A/B.
  - Constant tables from SPIR-V reflection (`r__vk_spirv_tables`, default 1): VS / PS tables come from
    the native compile (blocks as declared, the members the shader reads, textures / samplers numbered
    per stage). The D3D11 shader is virtual and its DXBC (cache, else FXC) is made only if D3D11 draws
    with it: 5 of 396 at Yantar. Input signatures on demand; native vertex layouts from the SPIR-V's
    semantic decorations (DXC keeps declaration-order locations, with gaps for unread inputs).
  - Check mode (`r__vk_spirv_tables 2`): every table against its DXBC's - 0 differ, 0 members only
    the SPIR-V reads (so native draws get exactly the values they got before; cross-session captures
    cannot show exactness: animation moves the whole frame between sessions, mean absdiff ~1.9).
  - Save: 0 Vulkan / 0 new D3D11 errors from startup under --vk-dbg; load time unchanged (13.4 s);
    fps neutral.
- **M4 is complete** against its definition: DXC to SPIR-V at load (background, disk-cached),
  constant tables from SPIR-V, pipeline state from StateManager's descriptions, native vertex input
  from the declarations, FXC only on demand, no D3D11 state / shader objects unless D3D11 draws.
  Still FXC: geometry / hull / domain / compute shaders (compute moves in M5).
- Left (performance, not M4): the per-frame wait for the previous frame's island work (~5%: one
  frame in flight; two need per-frame pools / ring / descriptor pools and a GPU-side frame barrier);
  the per-draw constant copy (a dedupe would need per-object constants split out).

### M5: remove the D3D11 device (started 2026-10-19)

**Census first.** The generated proxies now count every D3D11 call per method (`vk_d3d_calls`, every
600 frames; device calls also say how many reached D3D11). On the save, before any M5 change:
~425 context calls per frame - Map / Unmap 112 each (dynamic streams), viewports / scissors ~120,
clears ~28, copies ~5, ImGui's full state backup every frame, 40 sampler states and 4 SRVs created
every frame; at load ~7400 device calls reach D3D11 (1000 buffers, 2600 SRVs, 420 textures, 3074
queries, 122 RTVs).

**Steps (each leaves the game working, defaults on):**
1. (bf0c99fb) Per-frame churn and traffic the native path never needed: lazy dynamic streams,
   viewports / scissors kept in the context proxy, sampler states kept per anisotropy setting, no
   SRV recreation for an unchanged surface, no ImGui D3D11 pass when it draws nothing. Yantar
   108.6 -> 111.7 fps. What D3D11 still executes per frame at Yantar: ~12 RTV clears, ~5 DSV clears,
   ~5 copies, 5 OMSetRenderTargets, ~1 draw with its state, 1 query End.
2. GPU ops native outside sessions too: clears / copies of shared targets recorded into the frame's
   native work (today only inside an open session), D3D11 told nothing unless it uses the target.
   - (73ee2730) The lens flares run in a forward span (with their layer's clear); a clear / copy in an
     armed span opens its session. They were the last D3D11 draw in play at Yantar, and that one
     draw's hand-off to D3D11 and back cost a whole round trip: Yantar 108.9 -> 128.6 fps, 0 D3D11
     draws per frame in play. Lesson: the remaining cost is cross-API hand-offs, not D3D11's work.
   - Still on D3D11 at Yantar: 5 RTV clears + 1 DSV clear per frame in the gaps between sessions
     (scene_prepare, the frame's first clear, accumulator / volumetric clears during the island - the
     island clears its own native copies, so these only keep D3D11's copies right).
   - Tried and reverted: keeping a forward span's session open past its end for the next span. At
     Yantar no span continued one - every gap has a post-host submission (bloom, blur, SMAA, phase_pp),
     which must queue after the session's work; neutral at bunker. Fewer hand-offs needs the post host
     recording into the frame's session command buffer (unification), not longer sessions.
3. The last D3D11 draws: HUD / UI stubs, video (yuv2rgb), distort, and load-screen frames (today
   "no sessions on load frames"); then RCache's D3D11 draw path is unused in play.
   - (4a5001ad) Clears during a lighting island are recorded into the island (taken from D3D11,
     cleared, handed back); the sky motion-vector clear opens its session. Yantar ~+2%.
   - (f39cfc83, r__vk_ui_menu) Frames without a native scene (main menu, load screens, video) get a
     UI session from the frame's start; its depth-stencil is the native one cleared as D3D11's was
     (no import: D3D11's copy pass hung the GPU on load frames). The save from startup: 0 D3D11 draws
     in the whole session. Main-menu captures match up to the menu video's animation.
4. Queries: occlusion / timestamp queries as VK queries (the island path has VK occlusion queries).
   - (a9167831) R_occlusion makes a D3D11 query only for a query that is not native: 3074 -> 2.
5. Compute (HDAO, 3DFluid, SMAA when enabled) as VK compute, or the effect declined with a log.
6. Screenshots / debug capture read the VK image.
7. (35978f50: --vk-touch-census - which render targets the engine hands D3D11, by op. Yantar: ~17
   targets per frame (clears, five copies, OMSetRenderTargets of G-buffer / depth / motion vectors,
   shadow-map depth clears), ~100 never. Depth is not a per-frame cost any more: 1 real import in a
   session, the rest reused. The post host (2900 lines) keeps its own keyed-mutex snapshot images and
   submits; D3D11 copies its inputs into them - the next large piece is moving it onto the real
   targets and the frame's command buffer.)
   Further: post-host input snapshots native (5000cbfa, r__vk_pp_native_inputs); no D3D11 frame
   sync query (9300e483); --vk-raw-census counts everything that reaches D3D11 (proxied and the
   native side's interop calls), per method and (with --vk-touch-census) per target. Yantar: 29 D3D11
   calls per frame, all interop / sync - 14 Flush, 5 OM get/set pairs (the G-buffer bridge seeds), the
   rt_Position / shadow-map / base-depth clears in the gaps, 1 copy, ClearState.

   **Step 7 design (Vulkan-owned render targets).** A Vulkan image cannot be exported for D3D11 to
   open, so an owned target can never be handed to D3D11: it is only for targets nothing gives D3D11.
   - Device proxy: CreateTexture2D of a colour render target named on an allow-list (CRT::create
     passes the name as a hint) creates a virtual texture over a VMA image; its RTV / SRV / UAV are
     virtual views. Materializing one is refused and logged (D3D11 gets null).
   - Native side: ReplayImage gains "owned": no D3D11 object, no queue-family transfers (treated as
     permanently held), always GENERAL. Clears / copies of owned targets are native at any time (no
     session needed: queue order is the only ordering, D3D11 never reads them).
   - Grow the allow-list target by target, using the touch census as the guide; when every target is
     owned, the interop machinery (imports, keyed mutexes, depth bridges, the shared timeline) has
     nothing left and goes with the D3D11 device (step 8).
   - (9fa3f8f3, r__vk_owned_rts, opt-in) Step 7 started: the 37 targets the census found D3D11 is
     never handed (load and play) are Vulkan-owned - VMA images behind virtual D3D11 textures / views,
     no D3D11 resource at all. Native: owned ReplayImages (no import, no transfers), clears / copies on
     them native at any time, the forward guard replays draws into them. 0 validation errors, 0
     targets handed to D3D11, cross-session diff within the noise floor (no luma shift), save alive.
     Opt-in until an effects sweep (SMAA / DOF / sunshafts / SSFX settings) shows no D3D11 fallback
     is handed one. Next: the targets D3D11 still touches - rt_Position / motion vectors / temp_zb
     (OM binds of the G-buffer bridge seeds), the shadow-map and base depth (clears, copies), the
     offline target (presentation) - each needs its D3D11 user gone first.
   - (54447d27) on by default. (5015b9f0) +6 targets; generic0 / generic1 taken back off (the menu's
     first frames draw into them with D3D11 - a bind followed by a draw, which the touch census could
     not tell from a harmless bind).
   - (5e2a45da) Full census instead of extending the list by hand: --vk-raw-census --vk-touch-census
     classifies every target per session at each D3D11 draw / dispatch (drawn into / depth / sampled /
     UAV / other op / copied / free; vk_d3d_use lines). Launch-to-exit run (menu video, load, bunker,
     Yantar, effects sweep, rain, night, pause menu, second load): 47 free (all 43 owned + hdr10_halfres0/1,
     luminance_0/1, now owned), bloom1 copied by D3D11, 11 used by D3D11 - albedo, accum, position,
     generic0, generic1 (drawn + sampled), temp_zb, smap_depth, base_zb (depth), ssfx_motion_vectors,
     heat, offline (drawn). Those 11 are the rest of step 7, each needing its D3D11 user removed.
   - Found on the way: loading a save from inside a game crashed (0e5251a5, 3d7b8034) - the native side
     kept raw D3D11 pointers across the level load (owed depth export, depth shadow, lazy shadow
     composite, SGeometry native buffers by reused address). Fixed with vk_native_targets_released /
     _created hooks and a buffer generation count. The harness had only ever loaded from the main menu.
     Open: a weather switch gives sky / env cubemap view-type validation errors (2D view, cube shader),
     same with owned targets on and off.
   - The 11 (4e6a7833: the census names each D3D11 draw's origin - issuing function + shader pair):
     - Rain (dab26218, r__vk_rain_shadow / r__vk_rain_apply): render_rain's ~775 D3D11 caster draws /
       frame go through the native shadow path (into the map's [0, limit) square); draw_rain's three
       G-buffer passes replay in a forward span sampling the native rain map (lazy D3D11 composite,
       on demand for a D3D11 draw whose pass samples rt_smap_depth). Rain: image identical, 774 -> 0
       D3D11 draws, 95.3 -> 100.2 fps.
     - Menus / loading (401a2b05): the frame-UI session never armed after a fresh boot (needed the
       shared fence: now created on demand) and CRender::Render ended it before its no-scene returns
       (render_menu etc.): now only when a scene renders. An early lighting island (natively counted
       light-visibility queries) refused rain's span after a reload: closed first.
       Result: 0 D3D11 draws in every 300-frame window of a full session (menu video, two loads,
       effects, rain, night, pause menu).
     - fd52272b: generic0, generic1, accum owned (50 targets).
     - Left, all the native back end's own interop: G-buffer merged seed (2 draws / session: position,
       albedo, heat, ssfx_motion_vectors, base_zb), the depth import pass (base_zb), the shadow
       composite (smap_depth: ~0.4 eager + ~0.04 on-demand composites / frame although no D3D11 draw
       reads the map any more), D3D11 copies of temp_zb (depth shadow) and bloom1, and $offline
       (presentation). Next: make every shadow composite on demand (then nothing writes smap_depth on
       D3D11), then the seed / import / copies, then presentation.
     - The 8 (2026-10-19/20): owned depth targets (02e4b45a) - a depth-stencil on the depth list is a
       virtual texture with a virtual DSV / SRV and no image of its own, the D3D11 name of a depth image
       the native back end keeps; conditional lists (vk_native_target_ownable, r4_rendertarget.cpp: only
       when every reader / writer is native in this configuration, read at creation).
       - smap_depth (02e4b45a): the native shadow map is the only one - no composite (~770 D3D11 draws /
         session), no deferred clears. Grass shadows (9dc19ecd) are replayed with the game's shaders into
         the open native batch (they were D3D11 casters).
       - temp_zb (bc7b4bd2): the base depth -> 3D-scope depth copy always native (the depth shadow).
       - base_zb (60b5d194): the island depth-stencil is its only copy - imports always reuse it, nothing
         exported or owed, native clears, the G-buffer seed reads RCache's targets (no D3D11 fallback).
         0 depth imports per session.
       - position / albedo / heat / motion vectors and bloom1 (109ba50b): the merged-seed fallback gone
         with the owned base; an owned post-host input is snapshotted natively even with a session open.
       - $offline (05baad0f): HW's offline RT owned, presented from its image (GENERAL in, GENERAL out).
         Step 6 with it: screenshots read it back natively, encoded with WIC (JPG / PNG), the TGA writer
         and an uncompressed DDS for save / MP thumbnails - no D3D11 / D3DX. ImGui on its Vulkan back
         end (imgui_impl_vulkan, dynamic rendering) drawn onto it in queue order.
       - Found on the way: an island flush submitted without a timeline signal let the per-frame pool
         reset free a still-pending command buffer when a session ended right after a flush (crash
         after a load); every flush signals now.
       - Result (full census, owned on): all 59 render targets are Vulkan-owned; 0 copied / used by
         D3D11. Validation clean (the weather-switch cube view messages only). Yantar cross-session
         within noise at every step; screenshots / thumbnail / ImGui checked under --vk-dbg.
     - What still reaches D3D11 (Yantar, per frame): ~4-11 Flush (shared-fence signals), 1 ClearState,
       ~1.7 OMSetRenderTargets, ~0.6 Map / Unmap, ~0.6-1 CopyResource; at load: static buffers (virtual
       buffers are opt-in, H3), ~48 textures (uncompressed / cube / 3D: D3DX), their SRVs, 1 query,
       format checks. That is step 8.
   Resources Vulkan-created: render targets / depth as virtual objects over VK images (D3D11 twin
   only if D3D11 is handed one), the remaining D3DX texture loads (uncompressed, cube), queries,
   dynamic buffers; the keyed-mutex / shared-timeline interop then has nothing left to sync.
8. Null D3D11: run with no D3D11 device (every creation virtual, every D3D11-only path refused and
   logged); then R5VK stops linking d3d11 (HW.pDevice / pContext deleted, ImGui on its Vulkan
   back end).
   - DONE 2026-10-20 (engine a5e454c2, ad0f594d):
     - a5e454c2: --vk-null-d3d11 - HW creates no D3D11 device; pDeviceRaw / pContextRaw are generated
       null objects (vkNullD3D11.h, gen_null_d3d11.py) that do nothing and log each call site once.
       Every creation virtual or owned: buffers (CPU copy for Map), every DDS through the native parser
       (cube / array / volume / legacy formats), textures the engine builds, dynamic video textures,
       staging, queries, the post host's flare layer; the shared timeline orders native work alone.
       Volumetric smoke (3D fluid, D3D11 3D targets) declined. Sky / env cube views fixed on the way
       (an empty or mismatched slot gets a black view of the slot's own type).
     - Then the default: R5VK creates no D3D11 device and imports neither d3d11.dll nor d3dx11_43.dll
       (dumpbin: dxgi for adapters, d3dx9 math, D3DCompiler / dxcompiler left). The DDS loader and
       screenshots (including the async MP one) have no D3DX path under USE_VK. --vk-d3d11 loads
       d3d11.dll at run time for the interop paths behind the r__vk_* switches (diagnostics, A/B).
     - Refused and logged with no D3D11 device: the r__vk_* switches that hand a stage back to D3D11
       are held on (vk_null_d3d11_lock, at renderer creation and every frame); r3_msaa,
       r3_minmax_sm, -tsh, r4_enable_tessellation declined (no native MSAA targets / min-max map /
       tessellation stages).
     - FSR2 ported: the offline RT stays Vulkan-owned with FSR2 on; its depth / motion-vector /
       reactive inputs are owned targets the engine renders into; the dispatch keeps owned content
       (GENERAL in, GENERAL out). Owned vs the old D3D11-shared FSR2: 3.38 absdiff where one FSR2
       session differs from itself by 3.23. shaderFloat16 enabled (FSR2's FP16 shaders).
     - What still reaches the null objects: no-ops only (null render-target binds, ClearState,
       Flush, CheckFormatSupport). HW.pDevice / pContext remain as the API R4's shared sources call -
       the native back end's D3D11-shaped front (VkDeviceProxy / VkContextProxy), with nothing behind.
     - Verified: full census session under --vk-dbg (menu video, two loads, both spots, effects
       sweep, rain, night, pause menu) 0 Vulkan errors, clean exit; Yantar within noise of the
       interop build.
   - DONE 2026-10-20, the literal removal (engine 0ac4a886, ad750955):
     - HW.pDevice / pContext renamed HW.Dev / HW.Ctx across the render layers (145 files, all builds).
     - In R5VK they are VkRenderDevice / VkRenderContext (vkDeviceProxy.h / vkContextProxy.h, generated):
       D3D11's method signatures for the code R5VK shares with R4, not COM, nothing behind them -
       creation virtual / owned, clears / copies native, the rest logged once per call site.
       pDeviceRaw / pContextRaw, the null objects and --vk-d3d11 deleted, with every D3D11 half of the
       interop (bridges + D3D11 seeds, D3D11 composites, the 7.13 per-draw light replay, island
       imports, owed / lazy depth-stencil exports, keyed mutexes, the D3D11 fence, materialization of
       virtual objects, the D3D11 draw adapter, RCache's D3D11 draw path): -8000 lines.
     - Same verification as above (0 errors, clean exit, no unanswered call or undrawn draw); FSR2 0
       errors; Yantar 1.74 vs the build before (noise).
     - Comparing against D3D11 now means the DX11 exe (R4).
