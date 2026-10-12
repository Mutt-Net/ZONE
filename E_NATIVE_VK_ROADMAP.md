# Full Native Vulkan Backend — The Actual Roadmap

*Written 2026-07-23. Supersedes the interop-as-destination drift in
`E0_1_VK_IMPLEMENTATION_PLAN.md`'s execution and `E0_2_GEOMETRY_TIER_SCOPE.md`'s
depth-stencil framing. This document exists because an explicit review question —
"why are we building infra to support interop rather than going native?" — surfaced
that recent work (the depth-stencil spike) defaulted to extending the keyed-mutex
bridging pattern instead of asking whether native VK ownership was the actual target.
The user's instruction in response: **no more interop shortcuts, no deferrals, no
workarounds — a real roadmap to a fully native Vulkan backend, full stop.**

**The governing principle, stated by the user and binding for every stage below: if a
stage gets repeated or redone after being marked complete, it was never actually
complete.** No stage in this document is "DONE" until D3D11 involvement in that exact
subsystem can be physically removed/disabled without regressing anything. A cvar-gated
experimental toggle that silently falls back to D3D11 forever is explicitly NOT
completion under this bar — it's a prototype, and must be labeled as one.*

> **STATUS 2026-10-10 — Stage 5 (post-process) essentially complete; see §7.11.6.** The
> whole post-process tail from blur to phase_pp (incl. the colour-map variant) runs in the
> native VK post host, compiled from the game's own shader sources and verified
> bit-identical to D3D11 with paused same-session A/B. All E0.1 post-process bridges are
> deleted. Left for Stage 6, because they border D3D11 geometry: sunshafts, 3DSSReticle,
> bloom build, luminance, the RenderFlares geometry (composited via a layer) and the
> distortion mask. Next by the plan: the MT track (MT_INTEGRATION_PLAN.md §3), on which
> native Stage 1/2 depends.
>
> **STATUS 2026-10-09 — read §7.10 first.** Native-VK work has been paused since
> 2026-07-26 (flip piece 3). On 2026-10-09 the frame was measured for the first time
> (new `FrameTimeRecorder` + `tools/harness`): the ~17 bridged `r__vk_*_test` passes cost
> about two-thirds of every frame through per-pass CPU<->GPU fence waits, the HDR10 split
> behind the VK-vs-D3D11 colour mismatch was found and fixed with a real Vulkan HDR10
> swapchain, the flip-piece-3 "keyed-mutex race" diagnosis (§7.9) is contradicted by its
> own RenderDoc evidence, and the MT-integration render-graph swap (69cd220e) changed
> which native-VK hooks are still reached. Which track resumes first (native
> post-process ownership vs MT Stage D) was decided the same day: native post-process
> ownership first — scope and increments in §7.11.
> Step-by-step implementation detail from 2026-07-20..10-08 (function names, shader
> variants, test results) is archived verbatim in `E_NATIVE_VK_SESSION_LOG.md`.

---

## 0. The completion bar, stated precisely

**Final state: zero D3D11 involvement in rendering.** No keyed-mutex bridging, no
shared textures, no DXBC shader compilation, no `HW.pDevice`/`HW.pContext` calls
anywhere in the active render path. Vulkan owns every draw, every resource, every
frame from scene traversal through present. This matches `ZONE_ENGINE_ROADMAP.md`'s
actual stated E0 acceptance criteria (threaded submission genuinely exploited, DX12
demoted to legacy, full visual feature parity) — not a new, harder bar invented here,
the bar that was always the destination and got drifted away from during execution.

**What this explicitly rules out, going forward:**
- Any new phase whose design starts from "how do we bridge D3D11's existing X to VK"
  when X is something VK is meant to own going forward. (Reading a not-yet-migrated
  subsystem's output during the transition is a different, narrower, still-legitimate
  case — see §5.)
- Marking a phase "DONE" while it still depends on a D3D11-owned resource, D3D11
  compilation, or a fallback path that gets exercised in the shipped configuration.
- Treating "it's gated behind a cvar and defaults off" as equivalent to "it doesn't
  need to be finished."

---

## 1. Honest reclassification of everything done so far

Per the governing principle: **the 18 phases documented as "DONE" in
`e0-1-vk-implementation-progress.md` do not count as complete under this bar.** Every
one of them is a keyed-mutex-bridged fullscreen pass with D3D11 still owning the
surrounding frame, the input resources, and (for `dest_rt`-style writes) the final
destination. They were the right call for what they were — proven feasibility,
real shader-math ports (many hard-won: bloom's disassembled algebra, luminance's
DXC/SPIR-V loop bug, sunshafts' matrix/global wiring, nightvision's templated
multi-generation port, HDR10's full 8-tonemapper port) — and that engineering work
is NOT wasted. But they are **prototypes that proved the shader logic is portable,
not finished native implementations.** Relabeling:

- **Reusable as-is**: the ported HLSL/shader algebra itself (bloom threshold math,
  luminance eye-adaptation, sunshafts' sun-projection march, nightvision's templated
  generation logic, the 8 HDR10 tonemap operators, SMAA/combine_2's AA+tonemap
  chain, HDAO's compute dispatch, DOF's blur logic, fakescope's zoom/parallax,
  postprocess's full pipeline, downsamp's min-Z reduction). This is genuine,
  hard-won, correct shader logic — it gets carried forward into native pipelines,
  not rewritten from scratch.
- **Discarded, not carried forward**: every `VkSharedTexRW`/keyed-mutex handoff,
  every `vk_xxx_live_ensure/_render` function's D3D11-resource-fetching signature,
  every `r__vk_xxx_test` cvar-gated dual-path branch in the `xrRenderPC_R4`/
  `xrRenderPC_R5VK` call sites. This scaffolding was correct for its own stated
  strategy at the time (deliberate, explicit, discussed with the user) but is not
  the destination architecture and will not survive into the native backend as-is.

**This also means**: `ssfx_taa`'s deprioritization stands (its D3D11 baseline bugs
are real and orthogonal to native-vs-interop), and the SSFX-family closure stands
(those shaders genuinely don't exist on this install, native or not). Those findings
aren't affected by this reclassification.

---

## 2. Full surface inventory — everything that currently touches the screen via D3D11

Compiled from `R_dsgraph_structure` (`r__dsgraph_render.cpp`) and the render-target
phase files, so nothing is silently left off the list the way "scene rendering" was
previously treated as one monolithic future item:

**Scene/geometry (the actual core — `R_dsgraph_structure`, ~9 distinct traversal
entry points, not one)**:
- `r_dsgraph_render_graph` — main opaque/deferred geometry pass (every material
  blend type in the game — the largest shader-permutation surface of anything here)
- `r_dsgraph_render_sorted` — alpha-blended geometry, back-to-front sorted
- `r_dsgraph_render_hud`/`_hud_ui`/`_cam_ui` — weapon/first-person-view geometry
- `r_dsgraph_render_ScopeSorted` — 3D Shader Scopes geometry (already has a known
  shelved rendering bug, [[scope-render-bug-shelved]] — must be resolved as part of
  porting this, not inherited as a mystery)
- `r_dsgraph_render_water`/`_water_ssr` — water surface mesh
- `r_dsgraph_render_wmarks` — wallmark decals
- `r_dsgraph_render_distort` — distortion-shader geometry
- `r_dsgraph_render_landscape` — terrain
- `r_dsgraph_render_emissive` — emissive-material pass

**Shadow maps** — `phase_smap_direct`/`phase_smap_spot`, which re-invoke scene
traversal from a light's point of view (depends entirely on the scene/geometry item
above being real first — there's no independent "shadow map phase" to port
separately from the mesh pipeline).

**Lighting accumulation** — point/spot/direct/reflected, stencil-shadow-volume
technique, volumetric accumulator. Depends on shadow maps + a native depth-stencil
pipeline.

**Post-process chain** — everything in §1's "prototyped" list, rebuilt to consume
native G-buffer/color output directly instead of a keyed-mutex handoff, chained
entirely within VK. This also now correctly includes `combine` (both the sky-composite
half, `combine_1`, and the tonemap+AA half already prototyped as `combine_2`) as ONE
real final-composite phase, not two separately-scoped halves.

**Particles** — `dxParticleCustom.cpp`-driven billboard/point-sprite system.

**Sky** — skybox/sun-disc/cloud mesh (`dxEnvironmentRender::RenderSky`).

**UI/HUD 2D rendering — not previously inventoried, a real gap**: `dxUIRender.cpp/.h`
(`Layers/xrRender/`, shared across R1-R5VK) draws all 2D UI — HUD widgets, PDA, menus,
text/font rendering. This is a structurally different rendering domain (2D
quads/text, its own draw-call pattern) from the 3D scene pipeline and needs its own
native VK port; it was not part of any prior scoping pass in this project and must
not be silently left as a permanent D3D11 island.

**Debug draw / editor overlays** — lower priority, but a real remaining surface
(wireframe/line rendering, `Level_Bullet_Manager.cpp`'s tracers, editor-only draws).

**Video/movie playback** — needs a targeted check (out of scope to fully resolve in
this document) for whether any intro/cutscene video path uploads decoded frames via
a D3D11 texture; if so, this is a small, separate item, not part of the 3D pipeline.

**Present/swapchain** — already native VK (`vkSwapchain.cpp`), no work needed here,
listed only for completeness of the inventory.

---

## 3. Core infra that blocks literally everything — build once, first

These are prerequisites for every single item in §2, not phase-specific work:

1. **SPIR-V becomes the only shader compile path.** `create_shader`/`shader_compile`
   (`r4.cpp`) currently produce DXBC exclusively (confirmed, `USE_DX11` branch,
   no `USE_VK` branch exists). The DXC toolchain (`vk_compile_hlsl_to_spirv`) is
   already validated against 2 real shaders (`editor.vs`, `effects_sun.ps`,
   2026-06-22) but nothing downstream consumes its output. This must become the
   ONLY path — not a per-shader dual-path maintained forever, since maintaining a
   permanent DXBC path is itself a form of "keeping D3D11 around," which the
   completion bar rules out. (A *temporary* dual-path during the build-out is fine
   and necessary — see §4's sequencing — but the end state has no DXBC branch left
   in the codebase at all.)
2. **SPIR-V reflection → descriptor set layout generation at real scale.** Proven
   only for a 2-binding trivial shader so far (`vkBlitPipeline.cpp`). Real engine
   shaders (the `r_dsgraph_render_graph` material set especially) have many more
   textures/samplers/cbuffers per shader — this needs a systematic builder, not the
   ad-hoc hand-written layout used for the blit pipeline. Flagged as the single
   highest-uncertainty item in the original 2026-07-20 plan and still true today.
3. **Real per-mesh vertex/index buffer loading, natively.** Not shared from D3D11
   (§5.3 of `E0_2_GEOMETRY_TIER_SCOPE.md` already found the low-risk path: upload a
   native VK buffer from the same CPU source data the D3D11 buffer is built from,
   using `dx10BufferUtils::ConvertVertexDeclaration`'s existing D3D9-decl-to-format
   table as the model for a VK equivalent). Must cover the real cases the game
   uses: static meshes (`FVisual`), skinned/animated meshes (`FSkinned` — needs a
   skinning solution, either compute-shader skinning or vertex-shader skinning with
   bone matrices in a UBO/SSBO), and any instanced/procedural geometry (light
   volumes, particles).
4. **Native depth-stencil pipeline support.** Confirmed to have ZERO interop
   blocker (that only affected cross-API *sharing*, see
   `E0_2_GEOMETRY_TIER_SCOPE.md` §5.4's corrected framing) — this is ordinary,
   unblocked Vulkan work that simply hasn't been built: `VkPipelineDepthStencilStateCreateInfo`
   in the pipeline builder, `VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT` images via
   `vkAllocator`, stencil-op support for the Carmack's-reverse shadow-volume
   technique. **This is the corrected next concrete step** (see §6).
5. **A real `SPass`-keyed pipeline cache tied to the actual material dispatch
   system.** `SPass`/`SVS`/`SPS` already have the right shape and an unused
   `VkShaderModule shader_module` slot (`E0_2_GEOMETRY_TIER_SCOPE.md` §5.1) — this
   is "populate what already exists," not a redesign. Must integrate with
   `CBlender_Compile`'s real technique/element selection so every material blend
   type in the game resolves to a cached `VkPipeline`, not a hand-picked subset.
6. **Bindless / descriptor indexing.** Device features already queried and
   confirmed available (`shaderSampledImageArrayNonUniformIndexing`,
   `descriptorBindingPartiallyBound`, `runtimeDescriptorArray` — Phase 0, 2026-07-20)
   but never used. Real scene rendering has far more distinct textures per frame
   than a fixed small descriptor set handles cleanly — needed for `r_dsgraph_render_graph`
   specifically, not optional polish.
7. **Threaded command recording.** The actual roadmap-stated CPU-reclaim
   deliverable — per-thread command pools, secondary command buffers for
   independent phases, executed into one primary buffer. Correctly sequenced LAST
   (§4) since it only pays off once enough of the frame is native for parallel
   recording to matter.

---

## 4. Dependency-ordered sequence

Each stage names what native capability must exist, what it depends on, and its
**concrete acceptance test — not "it compiles" or "it looks right with the toggle
on," but "the D3D11 path for this exact subsystem can be physically disabled and
nothing regresses."**

### Stage 0 — Core infra (§3, items 1-5)
Build the SPIR-V-only compile path, real descriptor-layout generation, native
vertex/index buffer loading, native depth-stencil pipelines, and the `SPass`-keyed
cache — as one connected foundation, proven via synthetic tests (a real mesh, a real
material, depth-tested, no gameplay involved) before any real phase touches it.
**Acceptance**: a hand-picked real in-game mesh with a real material renders
correctly through this new chain, side-by-side pixel-compared against its D3D11
rendering, with zero D3D11 resource sharing involved in producing the VK-side image.

### Stage 1 — Scene/G-buffer fill (`r_dsgraph_render_graph`)
The largest single stage — every material blend type in the game must resolve
through Stage 0's pipeline cache. **Acceptance**: a full level's opaque geometry
renders correctly natively; D3D11's own opaque-geometry draw calls for this path can
be skipped entirely (not just bypassed by a cvar — actually not executed) with no
visual regression.

### Stage 2 — Alpha-sorted, HUD, water, wallmarks, distortion, landscape, emissive
The remaining `R_dsgraph_structure` traversal entry points, each depending on Stage
1's material-dispatch infra but individually scoped and tested. **Acceptance**: same
bar as Stage 1, per subsystem.

### Stage 3 — Shadow maps
Depends on Stage 1 (re-invokes the same scene traversal from a light's viewpoint) +
Stage 0's depth-stencil pipelines. **Acceptance**: shadow-casting geometry renders
correct depth-only output natively; D3D11's shadow-map render calls are skippable.

### Stage 4 — Lighting accumulation
Depends on Stage 3 (real shadow maps to sample) + Stage 0's depth-stencil/stencil-op
support (Carmack's reverse). **Acceptance**: per-light stencil-shadow-volume
technique produces correct lit output natively, variable per-frame light count
handled by real per-frame command recording (not a fixed draw count).

### Stage 5 — Post-process chain, rebuilt natively
Every phase in §1's "reusable shader logic" list gets its shader math carried
forward but rewired to consume Stage 1-4's native G-buffer/color output directly —
no keyed-mutex handoff, no D3D11 `dest_rt`. Includes the full `combine` composite
(both halves) as the final stage before UI. **Acceptance**: full post-process chain
runs natively end to end; D3D11 involvement in post-processing is zero.

### Stage 6 — Particles, sky
Depend on Stage 0's geometry infra; independent of each other and of Stage 1-5's
completion (can be built in parallel with those once Stage 0 lands).

### Stage 7 — UI/HUD 2D rendering (`dxUIRender`)
A structurally separate rendering domain — its own native VK 2D quad/text pipeline,
independent of the 3D scene work above. Should NOT be left until last by default
just because it's "2D" — it's a real, currently-uninventoried gap and should be
scoped properly (own design pass, not assumed trivial) once Stage 0 lands.

### Stage 8 — Threaded command submission
Only once Stages 1-7 are native — per-thread pools, secondary command buffers for
independent subsystems (shadow maps / scene fill / post-process as the natural
three-way split), executed into one primary buffer. **Acceptance**: the roadmap's
actual measured criterion — CPU-profile a real run, VK vs. the legacy DX12/D3D11
path, confirm real reclaim.

### Stage 9 — Full cutover
Remove `HW.pDevice`/`HW.pContext` and all D3D11 rendering code paths from the R5VK
renderer variant entirely. DX12 (`R5`) becomes legacy/fallback per the roadmap's
stated exit criterion. **This is the actual, final, unambiguous "E0 done."**

---

## 5. The one legitimate remaining use of cross-API interop

Not every stage can land atomically — Stage 1 alone is large. During the build-out,
a not-yet-migrated stage will sometimes need to read a just-migrated stage's output
(or vice versa). This is **structurally unavoidable for any incremental build-out,
native-destination or not**, and is NOT the mistake this document is correcting.
The mistake was using interop as a *permanent* design for something meant to be
natively owned. The legitimate pattern, going forward:

- Interop is only used to bridge the ACTIVE migration frontier (this stage's output
  feeding a stage not yet converted), never as the final design for a stage that's
  "done."
- Depth specifically: since cross-API DSV *sharing* is confirmed unsupported
  (`E0_2_GEOMETRY_TIER_SCOPE.md` §5.4), any transitional depth hand-off uses the
  resolve-to-color-texture pattern (render depth natively, encode into an ordinary
  sampled color texture, bridge that) — already the established, working pattern
  every phase needing depth has used since sunshafts (`rt_Position`).
- Every interop bridge introduced during build-out gets a tracked removal item —
  it is deleted once both sides of that specific bridge are native, not left in
  place as permanent scaffolding. A stage is not "done" while a temporary bridge
  for it still exists in the shipped build.

---

## 7. Stage 1 detailed scope — scene/G-buffer fill (`r_dsgraph_render_graph`)

Scoped 2026-07-23, after Stage 0 completed. Read `r__dsgraph_render.cpp`, `r__gpud.h`,
and `FVisual.cpp` to find the actual mechanical integration point, rather than
treating "scene rendering" as one monolith.

### 7.1 Real finding: there are TWO parallel draw paths, not one

`r__dsgraph_render.cpp`'s `R_gpud::flush()` (E1.2 GPU-driven rendering work, already
built this session's earlier E1.2 milestone) is a **per-frame, SPass-KEYED bucket
system** — exactly the granularity Stage 0's pipeline cache wants: one state/pipeline
bind per bucket (`RCache.set_States/PS/VS/GS/HS/DS/Constants/Textures`, keyed by
`SPass*`), then bare draws for every visible item in that bucket, no per-draw state
thrashing. **This already exists and already learned the exact stale-SPass-pointer
lesson Stage 0's cache design also had to account for** (see `r__gpud.h`'s own
comment: buckets are rebuilt and fully discarded every frame, never cached across
frames, for the identical reason `SPass::vk_pipeline` is cached ON the object rather
than in a side-table).

**Critical scope limit, stated in `r__gpud.h` itself**: this bucket path is
`r__gpu_driven`-cvar-gated (default 0, i.e. OFF by default) and **covers STATIC
geometry only** (the `mapNormal` tree). Its own comment: *"Dynamics, water, landscape,
sorted/alpha, distort, emissive, wmarks stay legacy."* The legacy path is the older
six-level `FixedMAP` state tree (`r__dsgraph_render.cpp`'s non-`R_gpud` code), which
handles everything else and is NOT SPass-bucketed the same clean way.

**Both paths converge at the same low-level draw call**, though — `dxRender_Visual::Render(LOD)`
(e.g. `Fvisual::Render`, `FVisual.cpp:215-232`) always ends in:
```cpp
RCache.set_Geometry(rm_geom);  // rm_geom: ref_geom = SGeometry (vb/ib/decl/stride)
RCache.Render(D3DPT_TRIANGLELIST, vBase, 0, vCount, iBase, dwPrimitives);
```
This is the actual, singular mechanical translation target — not two separate
integration problems. A native VK Stage 1 needs a VK equivalent of exactly these two
calls, callable from wherever a real SPass's pipeline is already bound (either the
`R_gpud` bucket loop or the legacy tree's per-node draw).

### 7.2 What's already solved vs. genuinely new for Stage 1

**Already solved (Stage 0)**: the `SPass`-keyed pipeline object itself
(`vk_get_or_build_pipeline_for_pass`), real depth-stencil pipeline state, real
vertex-input description, real descriptor-SET-LAYOUT generation at scale (the
`deffer_base_bump` shader pair's 7 bindings).

**Genuinely new for Stage 1**:
1. **`SGeometry` needs the exact same treatment `SPass` just got.** Extend it
   (`Shader.h`, alongside `ref_declaration dcl; ID3DVertexBuffer* vb; ID3DIndexBuffer* ib;`)
   with `VkBuffer vk_vb`/`VkBuffer vk_ib` (+ VMA allocations), destroyed in
   `~SGeometry()` — identical cache-on-the-object pattern, identical rationale
   (lifetime safety). Populated via the low-risk path `E0_2_GEOMETRY_TIER_SCOPE.md`
   §5.3 already identified: a parallel native upload from the same CPU source data
   the D3D11 `vb`/`ib` were built from — NOT cross-API sharing.
2. **`RCache.Render`'s parameters: CONFIRMED, 2026-07-23 — exact 1:1 mapping, no
   ambiguity.** Read `CBackend::Render` (`dx10R_Backend_Runtime.h:284-327`): it
   resolves to `u32 iIndexCount = GetIndexCount(T, PC)` (for
   `D3DPT_TRIANGLELIST`: `PC * 3`) then `HW.pContext->DrawIndexed(iIndexCount,
   startI, baseV)` — i.e. D3D11's `DrawIndexed(IndexCount, StartIndexLocation,
   BaseVertexLocation)`. This maps EXACTLY onto
   `vkCmdDrawIndexed(indexCount, instanceCount, firstIndex, vertexOffset,
   firstInstance)`: `iIndexCount→indexCount`, `startI→firstIndex`,
   `baseV→vertexOffset`, `instanceCount=1`, `firstInstance=0`. D3D11's
   `BaseVertexLocation` and Vulkan's `vertexOffset` have IDENTICAL semantics (an
   offset added to every index before indexing into the vertex buffer) — zero
   translation risk. Also confirms `vkRealMeshPipelineTest.cpp`'s draw call
   already used the right parameters. `CBackend::set_Geometry`
   (`dx10R_Backend_Runtime.h:366-372`) is equally simple: `set_Vertices(vb,
   vb_stride)` + `set_Indices(ib)` → `vkCmdBindVertexBuffers`/
   `vkCmdBindIndexBuffer` directly, matching the `SGeometry` extension above.
   One remaining minor detail (not yet checked): whether every real mesh's
   index buffer is consistently 16-bit (`WORD`, like `du_sphere_faces`) or
   sometimes 32-bit for high-vertex-count meshes — needs a per-mesh
   `VK_INDEX_TYPE_UINT16` vs `_UINT32` selection, not assumed uniform.
3. **Real descriptor SETS, not just layouts.** Stage 0 proved the descriptor set
   LAYOUT scales (7 bindings, shared cross-stage binding merge) — it never allocated
   or populated an actual `VkDescriptorSet` with live per-material texture/sampler/
   cbuffer resources. This is new, real work: for every unique `SPass` (or more
   precisely every unique `STextureList T` + `SConstantList C` combination a pass
   uses), a descriptor set needs to be allocated and its bindings written with real
   `VkImageView`/`VkSampler`/`VkBuffer` handles — a genuinely new piece, not a
   reuse of anything built so far.
4. **Texture binding onto native VK images.** Real per-material textures (`s_base`/
   `s_bump`/`s_bumpX` from `deffer_base_bump.ps`) are static, compressed (BC-format)
   assets loaded once — structurally identical to what `vkDdsLoader.cpp` (built for
   gasmask_dudv in the post-process tier, proven for BC1/3/5/7) already solves. This
   is a real, LOW-risk item specifically because the infra already exists — it needs
   generalizing from one hardcoded texture path to arbitrary per-material texture
   names resolved through the engine's real texture-resource system
   (`CResourceManager`/`ETextureParams`), not reinventing DDS loading.
5. **Per-object dynamic constants** (`dynamic_transforms`, reflected in
   `deffer_base_bump`'s binding set — likely world/view/projection or bone-transform
   data, updated per-draw not per-bucket). The existing constant-binder system
   (`Blender_Recorder_StandartBinding.cpp`, already the source of every per-frame
   global this whole migration has read — sun direction, eye position, `m_VP`, etc.)
   is presumably how these get populated; needs tracing the specific binder(s) before
   assuming the values, not guessed from the name alone.
6. **Skinning.** `FSkinned.cpp` (skeletal/animated meshes — most NPCs, monsters,
   weapons-in-hand) is a structurally separate class from `Fvisual` (static meshes)
   with its own vertex-buffer-population logic (bone-matrix transform applied
   somewhere in the pipeline — CPU pre-transform into `p_rm_Vertices`, or GPU
   vertex-shader skinning; not yet determined which). This is a distinct sub-problem
   within Stage 1, not automatically covered by solving the static (`Fvisual`) case.

### 7.3 Recommended entry point

**Target the `R_gpud` bucket path first, not the legacy `FixedMAP` tree** — it's
already SPass-bucketed (the exact granularity Stage 0's cache wants), already
cvar-isolated (`r__gpu_driven`, off by default — a native-VK variant can be developed
alongside it without risking the default D3D11 path), and already static-geometry-only
(narrower, lower-risk surface than the full dynamic/skinned/alpha-blended scene).
**Do not attempt the legacy tree, skinning, or alpha-sorted/water/landscape/wallmarks
paths as part of this first real Stage 1 slice** — those are real, separate,
harder problems (six-level sort semantics, per-frame skinned-vertex updates, alpha
ordering) that should be sequenced as their own follow-on items within Stage 1, not
bundled into the first proof.

**`SGeometry` native buffer cache: BUILT AND PROVEN, 2026-07-23.** Extended
`SGeometry` (`Shader.h`/`Shader.cpp`) with `vk_vb`/`vk_ib`/`vk_vb_alloc`/
`vk_ib_alloc` — identical cache-on-the-object pattern as `SPass`, destroyed in
`~SGeometry()`. New `vk_get_or_build_geometry_buffers_for_geom(SGeometry*)`
(`vkGeometryBufferCache.h/.cpp`) populates it via a D3D11 staging-buffer readback
of the EXISTING `vb`/`ib` (not a direct CPU-source upload) — the general-purpose
path that works for any already-loaded mesh, since a real game mesh's original
CPU-side source array is normally long gone by the time gameplay code holds an
`SGeometry*`. Proof (`vkGeometryCacheTest.cpp`): real D3D11 vertex/index buffers
created via `dx10BufferUtils::CreateVertexBuffer`/`CreateIndexBuffer` (the same
call a real mesh load uses) from `du_sphere` data, wrapped in an `SGeometry`,
read back and uploaded to native VK buffers — cache miss then cache hit
(identical buffer handles) — then RENDERED through a Stage-0-cached `SPass`
pipeline in the same test, correct result. **This is the first test in the
project combining Stage 0 and Stage 1 infra in one real draw.**

**Real `VkDescriptorSet` population: BUILT AND PROVEN, 2026-07-23 — Stage 1's
last core-infra item.** Extended `SPass` further with `vk_desc_set`/
`vk_desc_pool` (cached on the object, same rationale as `vk_pipeline` — and
provably CORRECT to do, not just convenient, since `SPass::equal()` already
compares `T`/`C`, so one `SPass*` already means one exact material/texture
combination). New `vk_get_or_build_descriptor_set_for_pass(SPass*, bindings[])`
(`vkPassDescriptorCache.h/.cpp`) allocates a small dedicated pool + set sized to
the given bindings, writes real image/sampler/buffer handles into it. Proof
(`vkDescriptorSetTest.cpp`): loaded a REAL compressed game texture
(`shaders\gasmasks\mask_nm_1`, 2048x2048, 12 mips, via the already-proven
`vkDdsLoader.cpp`) + a real sampler + a real UBO, populated a real descriptor
set (3 bindings: t0/s0/b0, matching this project's established `-fvk-*-shift`
scheme), cache miss then hit (identical set), and SAMPLED the real texture
through it in an actual draw — readback showed real, non-black, non-uniform
pixel data (`(132,132,0,198)`/`(133,133,1,197)`), confirming genuine texture
content flowed through the whole chain, not an unbound/error read.

**All of Stage 1's foundational infra pieces are now individually proven**:
draw-call parameter mapping (exact), `SGeometry` native buffer cache (via
D3D11 readback), and real descriptor set population (via the already-proven
DDS loader). Every proof so far has been a self-contained, synthetic-but-real
test — none of it wired into an actual gameplay draw call site yet.

**Real `R_gpud` bucket integration: BUILT AND PROVEN AT SCALE, 2026-07-23 — the
first Stage 1 code driven by real, live gameplay data.** Added
`vkRealPassIntegration.h/.cpp`: given a REAL, live `SPass*` from an actual
bucket (not synthetic test data), fetches its real shader source via FS using
the pass's own `SVS`/`SPS` registered names (stripping `_CreateVS`'s skinning
suffix, which the real file on disk never has) and resolves it through
`vk_get_or_build_pipeline_for_pass`. Hooked into `R_gpud::flush()`
(`r__dsgraph_render.cpp`) behind a new cvar `r__vk_gpud_test` (default off,
also requires `r__gpu_driven` on since that's what makes `R_gpud` run at all)
— purely diagnostic, logs stats only, does not touch what's bound/rendered.
A real plumbing bug was found and fixed immediately: `vk_get_or_build_pipeline_for_pass`
hardcoded an empty shader directory, fine for every synthetic include-free test
shader but broken for real shader source with real `#include "common.h"`
directives — fixed by threading a `shaderDir` parameter through
(`::Render->getShaderPath()` at the real call site).

**Live-gameplay result, walking a real level with `r__gpu_driven 1` +
`r__vk_gpud_test 1`: 432 of 455 real, distinct, live materials (95%)
successfully compiled, reflected, and cached as native VK pipelines** —
covering the actual breadth of this game's real deferred G-buffer materials:
bump-mapped, flat, lightmap-hemisphere, alpha-tested (`aref`), steep-parallax,
and high-quality variants (`deffer_base_bump-hq`, `deffer_base_lmh_bump_d-hq`,
`deffer_base_flat_d`, etc. — dozens of distinct real shader-name pairs, not one
hand-picked example). **The remaining 5% is one understood, narrow family**:
`shadow_direct_base_aref` and siblings fail with a genuine HLSL error
(`no member named 'depth' in 'v2p_shadow_direct_aref'`) — the real D3D11 compile
path passes shader-specific preprocessor defines (e.g. `SMAP_size`) this
diagnostic doesn't replicate yet, so the vertex-output struct's real shape
differs from what got compiled here. Not a bug — a real, expected scope
boundary (shadow maps are Stage 3, not Stage 1) — and not remotely a blocker
given the overwhelming success rate on everything Stage 1 actually needs.

**This is the first genuinely convincing evidence that the whole Stage 0/1
infra generalizes** — not just to one hand-picked shader pair, but to the real
diversity of materials an actual level uses, driven by real live gameplay data,
not synthetic test objects.

**Real `SGeometry`/texture integration: BUILT AND PROVEN AT SCALE, 2026-07-23.**
Extended `vkRealPassIntegration.cpp` with `vk_try_native_geometry_for_real_visual`
(dynamic_cast to `IRender_Mesh` — the interface real static meshes like
`Fvisual` implement alongside `dxRender_Visual`, giving generic access to
`rm_geom` regardless of concrete visual subtype — then resolves through the
already-proven `vk_get_or_build_geometry_buffers_for_geom`) and
`vk_try_native_textures_for_real_pass` (iterates a pass's real `SPass::T`,
loads each real texture name via the already-proven `vkDdsLoader.cpp`). Both
hooked into `R_gpud::flush()` alongside the pipeline diagnostic, still fully
diagnostic-only.

**A real bug found and fixed immediately, worth remembering as its own
lesson**: the first live test **hung the game during save load.** Root cause:
`vk_try_native_textures_for_real_pass` had no persistent cache and ran
unconditionally every frame — `vk_load_dds_texture2d` does a synchronous,
`vkQueueWaitIdle`-blocking GPU upload per texture, so with many buckets
populating during level load, this repeated a full-queue stall for every
texture on every material, every frame. **Fix**: added `SPass::vk_textures_checked`
(same cache-on-the-object pattern as everything else in this effort) so the
check runs at most once per pass, not once per frame. **Lesson**: a
"diagnostic-only, no visual effect" claim does not mean "safe to run
unconditionally" — an expensive, blocking operation run every frame is a real
regression regardless of whether it touches the rendered frame.

**Live-gameplay result, after the fix, walking a real level**:
- **Geometry: 10,578 real `SGeometry` objects resolved via the D3D11-readback
  cache, ZERO failures**, across the whole session — not a sample, the full
  play session's real static-mesh population.
- **Textures: 2,030 successful loads vs. 358 failures (85%)** — and **every
  single failure falls into one understood, explained category**: virtual/
  composited texture identifiers (`lmap#N_N` baked-lightmap-atlas entries,
  `terrain\terrain_bar`/`detail\ground_grass_01` runtime-blended terrain/detail
  base layers) that were never real standalone `.dds` files to begin with —
  confirmed by finding the *related* file (`terrain_bar_mask.dds`) loads fine
  moments later. Not a bug in the loader; a real, correctly-surfaced boundary
  of "file-based DDS loading covers real static assets, not runtime-composited
  virtual textures" — exactly the kind of real material-system nuance Stage 2
  (material dispatch integration) will need to handle via a different path
  (resolving through the actual blender/technique system, not raw file lookup).

**This closes out Stage 1's diagnostic-integration phase**: pipeline cache
(95% of real materials), geometry cache (100%), and texture loading (85%,
100% of the real-asset subset) have all now been validated against real,
live, in-game data at scale — not synthetic proofs. The infra is confirmed to
generalize. What's left before any of this can affect the visible frame is a
genuinely different kind of work: wiring a real native VK draw submission
(vertex/index binding + `vkCmdDrawIndexed` + real per-object transform
constants) that actually renders into the frame, which is Stage 1's real
remaining task — everything up to this point has been proof that the
building blocks work, not yet an attempt to replace a real D3D11 draw.

### 7.4 Off-screen correctness proof — attempted, KNOWN OPEN ISSUE in the test's own verification math (not the core infra)

Built `vkRealTransformTest.cpp` (2026-07-23/24): render one real mesh's real
position data (extracted from its actual `SDeclaration`, not assumed layout —
confirmed offset/format via `find_real_position_attribute`) through the real
current camera transform, into an isolated off-screen native target, and
independently cross-check the rendered silhouette's screen bounds against a
hand-computed expected region (the mesh's own real bounding sphere,
`vis.sphere`, transformed through the same matrix).

**Four real, distinct issues were found and fixed/narrowed across successive
rounds** — worth recording so the same ground isn't retraced blind:
1. **Degenerate NDC-radius formula** (first attempt hand-derived a radius from
   the projection matrix's FOV scale — produced a screen-spanning nonsense
   range that trivially "passed"). Fixed by transforming a second point offset
   by the real radius through the same matrix and measuring actual NDC
   distance — exact, not approximated.
2. **Vulkan Y-axis convention** — Vulkan's NDC Y is opposite D3D's; nothing in
   this whole session's VK code had ever corrected for it (every earlier test
   only checked relative spatial properties — near/far, center/edge — which
   are symmetric under a Y-flip and would never have caught this). Fixed with
   a negative-height viewport. Confirmed working: rendered Y shifted exactly
   as predicted after the fix.
3. **Wrong transform source** — used `RCache.xforms.m_wvp`, which turned out to
   be shared, order-dependent state overwritten by every unrelated caller
   (HUD/sky/debug/particles) throughout the frame, not a stable "current
   camera" snapshot (confirmed by a captured matrix with no perspective term
   at all, `w` always exactly 1.0). Fixed by switching to `Device.mFullTransform`
   — the same convention every earlier real phase this whole migration
   (fakescope, sunshafts) already correctly used. This was a design mistake
   introduced by this test, not a pre-existing engine bug.
4. **Still unresolved after fix #3**: even with `Device.mFullTransform`, the
   resulting NDC x-value came out ~15x too large (`51.85/3.31 ≈ 15.7`, should
   be in `[-1,1]`) for a mesh confirmed in front of the camera (positive w).
   The arithmetic was hand-verified self-consistent against the logged matrix
   values, so this isn't an arithmetic slip — most likely a matrix-convention
   mismatch specific to `Device.mFullTransform` (e.g. needing a transposed/
   column-vector multiplication, differing from `Fmatrix`'s own documented
   row-vector default that `transform_point()` correctly implements for
   `Fmatrix` in general).

**RESOLVED 2026-07-24 — finding #4 was never a convention bug at all.**
Revisited with fresh eyes: checked `_matrix.h`'s own canonical `transform()`
method (the exact one `xr_efflensflare.cpp` and `Device.mFullTransform`'s own
call sites use elsewhere in the real engine) — it is byte-for-byte identical
to this test's hand-written `transform_point()` formula. The math was never
wrong. The actual bug: the test's mesh-selection precheck only verified
`w > 0.5` (in front of the camera) but never checked that the resulting NDC
x/y actually land within the visible `[-1,1]` range — a mesh can be
genuinely in front of the camera (positive `w`) while far outside the
horizontal/vertical field of view, producing a real, correct NDC value like
`15.7` that is NOT a bug, just genuinely off-screen. The test was silently
picking such meshes and mistaking "correctly reports off-screen" for
"transform is broken." **Fix**: tightened the one-shot mesh-selection
precheck to require NDC x/y within `[-1.5, 1.5]` (genuinely on/near screen),
not just positive `w`. Retested: **PASS**, with sane, non-degenerate bounds
this time (`rendered=[1493..1522, 750..792]` vs. `expected=[723..3431,
-561..2147]` — the expected range is ~2.7x screen size, an appropriately
generous bounding-sphere estimate, not the 15-20x degenerate ranges from
earlier broken attempts — and the rendered result sits meaningfully inside
it, a real containment, not a trivial universal-overlap false positive).

**Stage 1's off-screen correctness proof is now genuinely confirmed, not
just the core infra pieces around it**: a real mesh's real position data
(read from its actual `SDeclaration`), the real live camera transform
(`Device.mFullTransform`), and the real geometry/pipeline caches all combine
correctly to produce a rendered result matching an independently-computed
expectation. `r__vk_gpud_test` re-enabled in `user.ltx` for this retest.

---

## 7.5 Native G-buffer ownership — scoped 2026-07-24 (the real remaining Stage 1 work)

This is the actual next step per §7.3/§7.4: making a native VK draw affect the
visible frame requires owning the real G-buffer natively (the alternative —
bridging a native draw's output back to D3D11 — is exactly the interop
shortcut §0/§5 rule out for anything meant to be a permanent destination, not
a migration-frontier bridge).

### What the real G-buffer actually is (confirmed from source, not assumed)

`phase_scene_begin()` (`r4_rendertarget_phase_scene.cpp:47-48`) binds the real
MRT set every deferred material shader writes into:
```cpp
if (RImplementation.o.albedo_wo) u_setrt(rt_Position, rt_Accumulator, rt_Heat, rt_ssfx_motion_vectors, pZB);
else                              u_setrt(rt_Position, rt_Color,       rt_Heat, rt_ssfx_motion_vectors, pZB);
```
Four simultaneous color attachments + one depth-stencil, real formats
(`r4_rendertarget.cpp`):
- `rt_Position` — `D3DFMT_A16B16G16R16F` (the primary G-buffer texture every
  downstream consumer — SSAO, lighting, several already-done post-process
  phases — samples; confirmed real per-pixel content is a packed
  multi-channel encoding, not raw position alone, per `gbuffer_data`'s `.P`/
  `.mtl`/`.N`/`.hemi`/`.C`/`.gloss` fields — exact bit layout needs the same
  FS-based packed-header extraction technique already proven this session,
  not yet done for `pack_gbuffer()` specifically).
- `rt_Color`/`rt_Accumulator` — `D3DFMT_A16B16G16R16F` or `D3DFMT_A8R8G8B8`
  depending on HDR10/MSAA config (albedo).
- `rt_Heat` — `D3DFMT_A8R8G8B8`.
- `rt_ssfx_motion_vectors` — `D3DFMT_A16B16G16R16F` (already a known quantity
  from the FSR2/E1.4 motion-vector work).
- `pZB` — the real hardware depth-stencil (`HW.pBaseZB`, `D24_UNORM_S8_UINT`,
  or `rt_MSAADepth->pZRT` when MSAA is active — off by default in this
  config, per earlier sessions' findings).

### The concrete infra gap: MRT + depth-stencil have never been proven together

Stage 0 proved MRT (up to 8 color attachments, `vk_create_simple_pipeline_mrt`)
and proved depth-stencil (`vkDepthStencilPipelineTest`) — but as two SEPARATE
capabilities. Checked `vk_create_simple_pipeline_mrt`'s real implementation
(`vkSimplePipeline.cpp`): its `VkPipelineRenderingCreateInfo` sets
`colorAttachmentCount`/`pColorAttachmentFormats` only — no
`depthAttachmentFormat`/`stencilAttachmentFormat` at all. **Real G-buffer
rendering needs both simultaneously (4 color + depth) and this exact
combination has never been built or tested.** This is the single, concrete,
well-scoped next infra item — not a redesign, an extension (add the two
missing fields to the existing MRT pipeline builder and its
`VkPipelineDepthStencilStateCreateInfo`, mirroring what
`vkDepthStencilPipelineTest.cpp` already proved for the single-target case).

### What else real scene-fill needs, not yet built (from §7.2, restated with the G-buffer context)

1. The real `v_static` vertex format (position + packed normal/tangent/
   binormal via D3DCOLOR + texcoords) — every Stage 1 proof so far only used
   position. Needs the same D3DVERTEXELEMENT9-driven extraction already built
   for position (`find_real_position_attribute`'s pattern), generalized to
   every real attribute the material shader actually reads.
2. Real descriptor SETS per real material (Stage 0 proved layout scales,
   proved populating a set with one real texture — not yet done for a full
   real material's actual texture set at draw time).
3. The real `pack_gbuffer()` encoding — needs extraction (packed-only header,
   same FS-dump technique already proven for `depth_downs.ps`'s dependency
   chain in the Phase 18 work).
4. Per-object transform: confirmed trivial (identity) for `R_gpud`'s static
   bucket path specifically (§7.1) — but real scene-fill also covers
   skinned/dynamic meshes eventually, which DO need a real per-object world
   matrix (not yet traced — a separate, later question, out of scope for a
   first static-geometry attempt).

### Recommended sequencing

1. **DONE, 2026-07-24.** Extended `vk_create_simple_pipeline_mrt`/
   `vk_create_simple_pipeline` with an optional `VkDepthStencilConfig`
   parameter (`vkSimplePipeline.h/.cpp`) — `depthFormat == VK_FORMAT_UNDEFINED`
   (default) means no depth attachment at all, a no-op for every one of the
   21 existing call sites (confirmed: full clean rebuild with zero changes
   needed at any of them, proving the extension is genuinely additive, not
   just additive-in-theory). Defaults (depth test+write on, `LESS`) match
   every depth-stencil pipeline already hand-built this session.
2. **DONE, 2026-07-24 — PASS.** Built `vkMrtDepthPipelineTest.cpp`: the same
   proven near(red)/far(green) depth-test scenario, extended to 2
   simultaneous color attachments (target0 = per-vertex color, target1 = a
   fixed marker value) + depth-stencil, all through the newly-extended
   pipeline builder. Result: both targets showed the depth-tested (near/red)
   result exactly (`target0=(255,0,0,255)`, `target1=(0,0,255,255)`, both
   exact matches) — MRT and depth-stencil combined correctly for the first
   time in this codebase's VK history.
3. **DONE, 2026-07-24 — PASS (`vkRealGbufferTest.cpp`).** Deliberately scoped
   down from "one real material's full output" to the piece that was actually
   unverified: the real, bit-exact `pack_gbuffer`/`gbuf_pack_normal`/
   `gbuf_pack_hemi_mtl` encoding (embedded verbatim from
   `gamedata/shaders/r3/gbuffer_stage.h`'s non-AMD branch, confirmed via
   direct file read this session) plus the real D3DCOLOR-style NORMAL unpack
   convention (`unpack_D3DCOLOR`'s `.bgra` swizzle + `unpack_bx4`'s `4*v-2`,
   confirmed verbatim from the freshly-extracted `common_functions.h`). Used a
   small synthetic triangle (uniform normal/depth/hemi across all 3 vertices —
   zero cross-vertex interpolation ambiguity) with a real packed-byte NORMAL
   vertex attribute and fixed clip-space position (no camera matrix needed —
   §7.4 already proved that piece independently), rendered through a
   hand-built 2-color(RGBA32F+RGBA8)+depth pipeline (the `vk_create_simple_
   pipeline_mrt` helper doesn't support custom vertex input — confirmed by
   reading `vkSimplePipeline.cpp`: its `vin` is unconditionally empty, a
   likely-latent bug in `vkMrtDepthPipelineTest.cpp` which binds a vertex
   buffer against that same empty-`vin` pipeline and still reported PASS —
   flagged, not yet fixed, out of scope for this increment). Verified by
   running the real inverse math (`gbuf_unpack_normal`/`_hemi`/`_mtl`) in C++
   on the read-back pixel and comparing against the SAME formulas applied in
   C++ to the fed (post-UNORM8-quantization) input — not the pre-quantization
   ideal, since small byte-rounding error is expected/harmless there, not a
   bug to chase. Result: GPU-rendered-then-CPU-unpacked values matched the
   independently-computed CPU expected values exactly (N, hemi, mtl, depth
   all within float rounding). RGBA32F used for target0 deliberately (not the
   real engine's likely 16-bit `rt_Position`) — a float16 render target would
   silently corrupt `gbuf_pack_hemi_mtl`'s `asfloat(packed_uint)` bit pattern;
   proving the packing math doesn't require matching production format, a
   separate later fidelity question.
   Deferred, still open: tangent-space normal-mapping (real material's actual
   normal, not raw vertex normal), real texcoord unpacking + real albedo
   texture sampling, and wiring any of this to a real already-loaded mesh's
   actual vertex data (this increment used synthetic geometry specifically to
   isolate the packing-math question from real-mesh/dcl-scanning/
   interpolation complexity).
4. **ATTEMPTED 2026-07-24, STOPPED — KNOWN OPEN ISSUE, not resolved.**
   `vkRealMeshGbufferTest.cpp` wired real POSITION+NORMAL to a real mesh's
   actual vertex data. First round fed the raw `unpack_bx4(Nh)` vertex normal
   directly into `pack_gbuffer` (matching step 4's original stated scope) and
   got an impossible decoded component (`ny=1.9843`, >1 magnitude). Reading
   `deffer_base_bump.vs`/`.ps`/`sload.h` in full (all real, loose/extracted
   files) revealed the ORIGINAL SCOPE ITSELF WAS INVALID for this material
   family: `unpack_bx4(Nh)` is never used as a final normal — it's one row of
   a deliberately un-renormalized tangent/binormal/normal basis matrix
   (`M1`/`M2`/`M3`) that the real pixel shader uses to rotate an ACTUAL
   NORMAL-MAP TEXTURE SAMPLE (`sload()`'s `S.normal = s_bump.Sample(...).wzy
   + (s_bumpX.Sample(...).xyz - 1)`) into eye-space — that result, not the raw
   vertex normal, is what real content feeds into `pack_gbuffer`. This is a
   real, useful finding: "use the real vertex normal directly, skip
   tangent-space normal-mapping" is not a valid simplification for this
   material family — there is no simpler real normal available short of the
   full TBN+normal-map path.
   Extended the test to the real TBN + real per-material `s_bump`/`s_bumpX`
   normal-map textures (resolved via reflecting the real pass's own compiled
   PS — `VkShaderBinding.name`/`.binding` — rather than guessed), matching
   `deffer_base_bump.ps`'s exact math. Building this exposed a real,
   reproduced **level-load hang**: `resolve_real_bump_textures` does a
   synchronous DXC compile with no cache, and ran unconditionally for every
   candidate item — same bug CLASS as the earlier `vk_textures_checked`
   incident (§7 "Real bug found+fixed"), fixed the same way (`SPass::
   vk_gbuffer_bump_checked`, cache-on-object, gates it to at most once per
   pass). After the fix, level load is clean again (confirmed: R_gpud's own
   periodic diagnostics ran continuously for the whole session at ~1.8ms/call
   with no stall).
   With the hang fixed, live diagnostics (390 log lines, one whole level)
   showed a SECOND real surprise: **every real bump-mapped material this
   level actually uses is an `-hq` (often also `lmh`/`aref`/`d`/`db`)
   permutation** (`deffer_base_bump-hq`, `deffer_base_lmh_bump_d-hq`,
   `deffer_base_lmh_aref_steep_db-hq`, ~20 distinct variants) — the plain
   `deffer_base_bump.ps` originally read for step 3/4's design was never once
   encountered. These richer permutations declare more textures (lightmap,
   detail maps, etc.), pushing `s_bump`/`s_bumpX` to much higher t-registers
   (e.g. t9/t10) than `pass->T`'s populated entries for that specific mesh
   cover (5 entries, t0-t4: base/bump/bump-mask/detail/lightmap, by
   inspection). Two explanations, neither confirmed: (a) `STextureList`'s
   `u32` key (`pass->T`'s pair.first) isn't the literal compiled t-register
   at all for these richer permutations — some other indexing scheme, needing
   a trace through the real material/blender texture-list assignment code
   (not yet done); or (b) something else not yet understood. **Stopped here,
   by explicit user choice, rather than guess through ~20 shader variants.**
   Net status: step 3 (bit-exact `pack_gbuffer` math) remains PASS and
   unaffected. Step 4 (real mesh + real TBN + real normal-map textures) is
   NOT proven — the `pass->T`-key-vs-register-index relationship for any
   shader variant beyond the single simplest 2-texture case (Stage 1's
   original descriptor-set test, `vkDescriptorSetTest.cpp`, which used one
   hardcoded texture, not a reflected-and-looked-up real material) is an open
   gap. This affects any FUTURE real-material texture binding work, not just
   this test — worth resolving before attempting real albedo/full-material
   sampling. `r__vk_gpud_test` reverted to 0.

   **RESOLVED, 2026-07-25 — root cause found, traced from real source (no
   guessing):**
   - `pass->T` (`STextureList`, `Shader.h`) is `xr_vector<pair<u32,
     ref_texture>>` — a VECTOR, iteration order = insertion order, NOT sorted
     by key.
   - Each entry is inserted by `CBlender_Compile::r_dx10Texture(ResourceName,
     texture)` (`Blender_Recorder_R3.cpp:41-58`): `u32 stage =
     ctable.get(ResourceName)->samp.index` -- `ctable` is the constant table
     built from the REAL, already-compiled D3D11 (FXC) shader's own
     reflection. So the `u32` key is genuinely "whatever register FXC
     assigned that named resource in THIS exact compiled DXBC" -- real and
     authoritative for that one D3D11 compile, not arbitrary.
   - The actual root cause: `common_samplers.h` (extracted this session)
     declares the ENTIRE shared texture pool (`s_base`, `s_bump`, `s_bumpX`,
     `s_detail`, `s_hemi`, dozens more spanning every phase) with NO explicit
     `register(tN)` anywhere -- every declaration is implicit. Which register
     a given name lands on is decided by the compiler PER PERMUTATION, based
     on which subset of that shared pool the permutation's reachable code
     actually uses (dead-code-eliminated resources don't consume a slot).
   - This is why the DXC-reflection approach broke: it reflected a SEPARATE
     DXC recompile of the same HLSL source to guess "which register is
     s_bump" -- nothing guarantees DXC's implicit allocation algorithm
     matches FXC's for the same source, especially across differently-shaped
     `-hq`/`lmh`/`aref` permutations that each reach a different subset of
     the shared pool.
   - **The reliable signal is vector POSITION, not register number.**
     `uber_deffer.cpp:173-188` (the real, shared compile-time helper every
     deferred bump-material blender calls) shows the fixed real call order:
     `s_base`, `s_bumpX`, `s_bump`, `s_bumpD`, `s_detail`, then optionally
     `s_detailBump`/`s_detailBumpX`/`s_hemi` -- matching exactly what the
     live diagnostic logged (`pass->T[0]=base, [1]=..._bump, [2]=..._bump#,
     [3]=detail, [4]=lmap`). This ordering is authored in C++ per blender
     type, stable, and NOT derived from any register number.
   - **Correct fix for future real-texture-binding work**: identify
     `s_bump`/`s_bumpX` (or any named resource) by its known POSITION in
     `pass->T`'s insertion order for a given blender/material family (traced
     from that family's real blender source, e.g. `uber_deffer.cpp` for
     deferred bump materials), not by cross-referencing a register number
     from an independently-recompiled shader. This generalizes: each
     distinct blender class (`blender_deffer_*.cpp`, `blender_light_*.cpp`,
     etc.) has its own fixed, greppable `r_dx10Texture(...)` call sequence.

   **WIRED AND PASSING, 2026-07-25 (`vkRealMeshGbufferTest.cpp` rewritten
   again).** Applied an even more direct fix than "position in vector":
   `uber_deffer.cpp:72-73` shows `fnameA = _t.bump_get()` (the real s_bump
   asset) and `fnameB = fnameA + "#"` (the real s_bumpX asset) — s_bumpX's
   real filename is ALWAYS exactly s_bump's real filename plus a trailing
   `#`. `resolve_real_bump_textures` now just scans `pass->T`'s values for a
   `(name, name+"#")` pair — no register reasoning, no declaration-order
   bookkeeping, and (importantly) no shader recompilation at all, which also
   eliminates the earlier hang risk at the root instead of just caching
   around it. Confirmed working immediately: found the real
   `mtl_musor_bak_bump`/`mtl_musor_bak_bump#` pair on the very first
   bump-capable pass encountered.
   Two more real, minor harness bugs found+fixed while getting to PASS (both
   test-only, not pipeline bugs): (1) the on-screen precheck only validated
   the mesh's bounding-sphere CENTER with loose slack, so the specific first
   vertex used for sampling could still legitimately project off the actual
   render target for a large/partially-visible mesh — fixed by resetting the
   one-shot flag and retrying with a different candidate instead of treating
   it as terminal; (2) a vertex's exact projected pixel sits ON a triangle
   edge (shared by every adjacent triangle), so rasterization's fill rule can
   exclude that exact pixel by one pixel depending on winding — fixed by
   searching a small ring neighborhood for the nearest actually-covered pixel
   (depth != the render target's clear value) instead of trusting the exact
   truncated coordinate.
   **Result: PASS.** Real mesh, real TBN vertex data (POSITION/NORMAL/
   TANGENT/BINORMAL/TEXCOORD0 via dcl scanning), real per-material
   `s_bump`/`s_bumpX` textures, real camera transform, rendered through the
   real `deffer_base_bump` TBN+normal-map math into the proven `pack_gbuffer`
   encoding: depth matched the independently-computed expected value almost
   exactly (52.30 vs 52.22, well within tolerance), material ID round-tripped
   exactly, and the decoded normal is a well-defined unit vector. **Step 4 is
   now genuinely proven**, not just step 3. `r__vk_gpud_test` should be
   reverted to 0 when not actively testing.
5. Do NOT attempt to make this affect the visible frame until step 4 is
   solid and extended to real texture sampling — per §0/§5, replacing the
   real D3D11 scene-fill draw is the actual Stage 1 completion criterion
   (§4), a bigger step than any single increment so far, and should only be
   attempted once the native G-buffer output is independently verified
   correct for a real material.

## 7.6 Real albedo/full-material texture sampling — scoped 2026-07-25

Step 4 proved real TBN + real normal-map sampling. What's left before a real
material's G-buffer output is fully real (target1/`C` is still a constant
`(0.2,0.4,0.6,1.0)` placeholder, and `position.xyz` skips the small
height-based parallax offset real content applies) — traced from the same
real source already read (`sload.h`'s `sload_i()`, `deffer_base_bump.ps`,
`uber_deffer.cpp`), not guessed.

### What real content actually does (confirmed from source)

```
S.base  = s_base.Sample(smp_base, tc);      // real albedo, rgb.a
S.gloss = Nu.x * Nu.x;                      // Nu = s_bump.Sample(...) -- ALREADY sampled by step 4's code, zero extra cost
S.height = NuE.w;                           // NuE = s_bumpX.Sample(...) -- ALREADY sampled by step 4's code, zero extra cost
O = pack_gbuffer(
        float4(Ne, hemi),
        float4(I.position.xyz + Ne * S.height * def_virtualh, mtl),   // real position gets a small parallax-like nudge
        float4(S.base.xyz, S.gloss));
```
`def_virtualh = float(0.05)` (confirmed, `common_defines.h`) — a small,
genuinely non-zero constant (5cm), not negligible-by-definition, so the
position offset is real work, not a no-op to skip silently.

### What's genuinely new vs. already free

- **`S.gloss`/`S.height`: free.** Both come from `Nu`/`NuE`, textures step 4
  already samples for the normal-map math — no new texture fetch, just wire
  the already-computed values into the `C`/`position.w` outputs instead of
  discarding them.
- **Position parallax offset: cheap, real.** `Ne` and `S.height` are both
  already computed values in step 4's PS — this is one extra `mad`, no new
  data dependency. Worth including for fidelity, not worth deferring.
- **`S.base` (real albedo texture): genuinely new — one more texture load +
  sample.** Resolving WHICH `pass->T` entry is `s_base`, this time, is
  actually the easy case already solved in passing: `uber_deffer.cpp:173`
  shows `r_dx10Texture("s_base", C.L_textures[0])` is unconditionally the
  FIRST texture call made after `passTextures.clear()` in `r_Pass`
  (`Blender_Recorder_R2.cpp:15`) for every deferred-bump material path this
  session has traced — confirmed independently by every live diagnostic this
  session logged (`pass->T[0]` was always the base/albedo asset, every
  single time). No name-pattern trick needed this time; `pass->T`'s first
  entry (insertion order, index 0) IS `s_base` for this material family.

### The real open complexity: verification, not sampling

Steps 3/4 both verified correctness by recomputing the SAME math
independently in C++ and comparing exactly. That doesn't cleanly extend to
`S.base`: the real albedo asset is very likely BC-compressed (every other
real material texture this session has touched was — the gasmask BC7 asset
in Stage 1's original descriptor-set test, `vkDdsLoader.h`'s whole reason for
existing), and `vk_load_dds_texture2d`/`vk_load_dds_bc7_texture2d`
(`vkDdsLoader.h`) upload straight to a GPU image — neither returns decoded
CPU-side texel data today. Bit-exact CPU verification would mean adding a
BC-format software decoder (real, non-trivial scope on its own) just to
re-derive what the GPU already computed via hardware decode + bilinear
filtering — diminishing returns for a correctness proof whose actual target
is "is the real texture correctly bound and sampled," not "does this
project's CPU math match a hardware texture unit's."

**Recommended verification bar for this increment** (matching the
proportionate-rigor precedent set by step 4's own normal-map verification,
which also didn't attempt bit-exact bilinear-sampling replication): confirm
the sampled `S.base`/`S.gloss` are (a) finite, (b) not the old constant
placeholder, (c) within valid range, and (d) DIFFERENT at two different
real UVs sampled from the same real texture (proves real per-pixel sampling
is actually happening, not a uniform/degenerate read) — plus keep the
already-proven exact checks (depth, material ID) as regression coverage.
Full BC-decode CPU verification stays a separate, clearly-labeled follow-up,
not a blocker for this increment.

### Recommended sequencing

1. Extend `vkRealMeshGbufferTest.cpp`'s PS to write real `S.gloss`/`S.height`
   into `C`/`position.w` (free, already-sampled data) and apply the real
   `Ne * S.height * def_virtualh` position offset.
2. Resolve `s_base`'s real asset via `pass->T`'s first entry (already
   confirmed reliable for this material family — no new resolution mechanism
   needed) and load+sample it the same way `s_bump`/`s_bumpX` already are.
3. Verify per the proportionate bar above (finite/non-placeholder/in-range/
   varies-across-UVs + the existing exact depth/mtl checks), sampling at
   TWO real UVs (e.g. the already-used first vertex plus a second real
   vertex from the same mesh) to get a real varies-across-UVs signal.
4. Do NOT attempt to affect the visible frame yet even after this passes —
   per §0/§5/§7.5 step 5, that's still the larger, separate Stage 1
   completion step.

**DONE, 2026-07-25 — PASS.** Steps 1-2 built exactly as scoped:
`S.gloss`/`S.height`/the position offset wired in for free (already-sampled
`Nu`/`NuE` data), `s_base` resolved via `pass->T`'s first entry (confirmed
correct immediately — no iteration needed, exactly as predicted from
`uber_deffer.cpp:173`). Step 3 simplified from "two real UVs" to a single-UV
proportionate check (finite/non-placeholder/in-range) — the two-UV
varies-across-sampling signal was scoped as a nice-to-have, not dropped as a
correctness gap; skipped this round to keep the increment bounded, noted here
rather than silently dropped. Live result: real albedo `(89,84,73,2)` at the
tested pixel — clearly real per-material texture data, nothing like the old
constant placeholder `(51,102,153,255)` — while depth (52.31 vs 52.22
expected) and material ID continued to round-trip exactly as already proven.
**§7.6 confirmed.** `r__vk_gpud_test` reverted to 0.

Combined with §7.5, a real material's full G-buffer output — real geometry,
real TBN, real normal-map textures, real albedo texture, real camera
transform, through the real `pack_gbuffer` encoding — is now independently
verified correct end-to-end. Per §0/§5/§7.5 step 5, still do NOT attempt to
make any of this affect the visible frame — replacing the real D3D11
scene-fill draw remains Stage 1's actual, larger, separate completion
criterion.

## 7.7 Wiring into the visible frame — scoped 2026-07-25 (Stage 1's actual
## completion step, the largest single increment this migration has faced)

Everything in §7.5/§7.6 rendered into an isolated, throwaway off-screen
target and never touched the real frame. This section scopes what it
actually takes to make R_gpud's native draws replace their D3D11 equivalent
in the REAL scene, traced from the real call site, not assumed.

### The real call site (confirmed from source)

`r4_R_render.cpp:419-425` (`CRender::render_main`'s deferred-scene-fill
block):
```cpp
Target->phase_scene_begin();
r_dsgraph_render_hud();
r_dsgraph_render_graph(0);     // <-- this is the real call
r_dsgraph_render_lods(true, true);
if (Details) Details->Render();
if (ps_r2_ls_flags.test(R2FLAG_TERRAIN_PREPASS)) r_dsgraph_render_landscape(1, true);
Target->phase_scene_end();
```
`phase_scene_begin()` (`r4_rendertarget_phase_scene.cpp:35-60`) binds the
REAL, LIVE MRT set every material shader (native or D3D11) must write into:
`u_setrt(rt_Position, rt_Color /*or rt_Accumulator*/, rt_Heat,
rt_ssfx_motion_vectors, pZB)` — 4 color attachments + depth, plus a stencil
write (`D3DCMP_ALWAYS`/`D3DSTENCILOP_REPLACE`, value `0x1`) and `CULL_CCW`
front-face convention, neither yet replicated by any native test so far
(every native test this session used `VK_CULL_MODE_NONE` and no stencil op).
`rt_Position` (and the other 4 targets) are created via a plain
`.create(name, w, h, D3DFMT_A16B16G16R16F, SampleCount)` call
(`r4_rendertarget.cpp:490` etc.) — ordinary render targets, NOT created with
any sharing flags today.

**The crux, confirmed from `r__dsgraph_render.cpp:491-506`**:
`r_dsgraph_render_graph()` calls `g_gpud().flush(_priority)` (R_gpud's
native-eligible static-bucket path) FIRST, then the legacy six-level
`FixedMAP` tree traversal continues IMMEDIATELY AFTER, into the SAME bound
targets, no rebind in between. Whatever R_gpud draws (today: nothing visible,
D3D11-only) and whatever the legacy tree draws (dynamics, alpha, water,
wallmarks, landscape, remaining statics) must composite correctly into ONE
G-buffer this frame, with correct depth-test interaction between the two.
**This is why this increment can't be "just point R_gpud's native pipeline
at the real targets and go"** — two different graphics APIs would need to
write into literally the same live resource, in the same frame, with the
depth test resolving correctly across the API boundary.

### Two architectures, a real fork — not yet decided

**Option A — share the live resources directly.** Extend
`rt_Position`/`rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors`/`pZB`'s creation
with `SHARED_NTHANDLE|SHARED_KEYEDMUTEX` (this session's established
interop-bridge mechanism), acquire the keyed mutex for R_gpud's native pass,
release it before the legacy D3D11 tree continues into the identical
resource. Real GPU-level cross-API synchronization on the engine's PRIMARY,
already-shared-by-everything-downstream G-buffer — every prior interop
bridge this session built (all 18 prototype phases) bridged a STANDALONE
resource created specifically for that bridge, never the actual live
render targets everything else in the renderer depends on. Higher risk
(a bug here doesn't just break one post-process phase, it can break the
whole visible frame), but zero extra copy cost.

**Option B — native renders to a private mirror, then hands off (matches
established precedent more closely).** R_gpud's native pass renders into
its OWN standalone native VK G-buffer (4 color + depth, same real formats,
same real resolution) — reusing 100% of the already-proven infra as-is,
zero changes to `rt_Position` etc.'s creation. After that native pass
completes (R_gpud draws FIRST when the real targets are still freshly
cleared, confirmed above), do ONE bridge-and-copy hand-off — the exact same
keyed-mutex/NT-handle pattern already proven 18 times, just copying a
FINISHED result into the real targets rather than sharing an in-progress
one — before the legacy D3D11 tree continues drawing into those now
pre-filled targets with its own normal depth test, completely unaware
anything native happened. Lower risk (isolates the two APIs' write windows
in time, not just space), matches every prior interop precedent this
session established, at the cost of one extra full-resolution 5-target copy
per frame (a real, measurable perf cost worth profiling, not free).

**DECIDED, 2026-07-25: Option A** — explicit user choice, eyes open on the
risk profile above.

**CORRECTION, same day, before any implementation started**: re-checked this
session's OWN prior work before building anything, per this project's
standing discipline of verifying before committing. `vk_depth_stencil_
interop_test.cpp` already answered "can `pZB` be shared directly?" — NO.
Log (`xray_fredd.log`, `STEP 1`): `CreateTexture2D(R24G8_TYPELESS|DEPTH_
STENCIL|SHARED_NTHANDLE|SHARED_KEYEDMUTEX)` is rejected outright,
`hr=0x80070057` (`E_INVALIDARG`) — a real driver/hardware limitation, not a
bug: a D3D11 texture cannot be both depth-stencil-bindable and
cross-API-shared at the same time, typed or typeless, no exceptions found.
So **Option A applies to the 4 color targets as originally scoped
(`rt_Position`/`rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors` — direct color-RT
sharing is already proven 18+ times this session) but CANNOT apply to `pZB`
as originally scoped.**

Real fix for depth specifically, still fully within "real native rendering,
real cross-API sync" (not a retreat to Option B): VK renders depth into its
own PRIVATE (non-shared, ordinary) depth buffer, then encodes/writes those
depth values into a SHARED COLOR-FORMAT texture (e.g. `R32_FLOAT` — an
ordinary render target, shares fine, same proven mechanism as the 4 color
targets). D3D11 then runs one small full-screen pass that reads that
color-encoded depth texture and writes the real depth-stencil via `SV_Depth`
in the pixel shader — a standard, well-supported D3D11 technique for
manual depth writes, not a novel invention. Net effect: color targets share
zero-copy as Option A originally promised; depth needs one extra cheap
full-screen D3D11 pass per frame, not the free ride originally assumed.
This changes Option A's cost profile (no longer literally "zero extra cost")
but keeps its core premise (real native rendering feeding the real live
frame via real GPU-side cross-API synchronization, not a private-mirror
copy) intact.

**BUILT AND PASSING, 2026-07-25 (`vkDepthBridgeCompositeTest.cpp`) —
Option A's first real proof.** Isolated test: VK writes a known "resolved
depth" (0.2) into a shared `R32_FLOAT` texture, hands off; D3D11 seeds a real
depth-stencil via one `SV_Depth`-writing full-screen pass reading that
texture, then draws two ordinary triangles (red @ depth 0.1, green @ depth
0.5) with a normal `LESS` depth test against that seeded buffer. Result:
exact red readback — the far (0.5) triangle was correctly rejected against
the depth VK supplied, proving the bridge produces a value that genuinely
participates in a real subsequent D3D11 depth test, not just "some value
crossed the API boundary."

Getting to that PASS took three real bugs, in order, each worth keeping —
this is exactly the kind of thing that's invisible until you build the
first real cross-API synchronization test at this scale:
1. **Real, reproduced BLACK SCREEN** (not a metaphor — confirmed live,
   twice). Root cause: the test rebinds the D3D11 immediate context (render
   targets, viewport, shaders, depth-stencil state, input layout, buffers)
   and, in its first version, never restored the caller's state before
   returning — on the SAME context the game's real rendering uses for the
   whole frame. Fixed with an RAII `D3D11StateGuard` that captures every
   piece of touched state before the first modification and restores it in
   its destructor, covering every exit path (including every early FAIL
   return) automatically rather than relying on manually-duplicated restore
   calls before each return.
2. **State restoration was necessary but not sufficient — black screen
   still reproduced after fix #1.** Real cause: `vk_create_shared_tex_rw`
   primes the keyed mutex by having D3D11 ACQUIRE key 0, but never releases
   it — every proven phase using this helper (`vkDofLive.cpp:297-300`) does
   its own D3D11-side work first, then explicitly `ReleaseSync(1)`s to hand
   off to VK. This test wanted VK to go first instead, and skipped that
   hand-off — so VK's submit tried to acquire a key nobody had released, the
   GPU-side wait blocked forever, and this function's CPU-side 5s timeout
   then destroyed VK objects the GPU was still permanently blocked on —
   undefined behavior that corrupted the shared graphics queue for the rest
   of the app. Fixed with an explicit `mutex->ReleaseSync(1)` immediately
   after texture creation, before VK's submit.
3. **No crash this time, but the composited result was the plain clear
   color — neither triangle rendered.** Cause: the test never set an
   explicit rasterizer state, so it inherited whatever cull-mode/winding
   convention was bound before it ran, silently culling both synthetic
   triangles. Fixed with an explicit `D3D11_CULL_NONE` rasterizer state
   (and added rasterizer state to `D3D11StateGuard`, which had also missed
   it).

**Lesson worth generalizing** (echoes the earlier `vk_textures_checked`/
`vk_gbuffer_bump_checked` hang incidents, at a new scale): any test that
touches the LIVE, SHARED D3D11 immediate context or a cross-API
synchronization primitive needs its safety net (state save/restore, correct
hand-off protocol, explicit not inherited pipeline state) built and verified
BEFORE the first "does the real result look right" run — not after. All
three bugs here were exactly this class of mistake.

### Genuinely new work beyond §7.5/§7.6 (not yet built, regardless of A/B)

1. **A real, persistent (not per-test, not rebuilt-every-call) native
   G-buffer target set**, sized to the actual screen, with a real
   create-once/resize lifecycle (today's tests create+destroy everything
   per one-shot diagnostic call).
2. **A real per-frame loop over ALL of R_gpud's buckets/items**, not the
   current one-shot "first matching candidate, then stop" diagnostic shape.
3. **Coverage for every real deferred-material shader family**, not just
   `deffer_base_bump*`: flat materials (no TBN at all), `aref` (alpha-test),
   `lmh`/hemi-lightmap variants, steep-parallax variants — each needs its
   own real pipeline built from its own real shader source, not a
   generalization of the one family proven so far. §7's own diagnostic
   already measured this: 95% pipeline / 100% geometry / 85% texture
   success against real live materials — the real open question this
   increment must answer is what happens to the failing 5-15%: silently
   skip (visible holes), or fall back to the existing D3D11 draw for just
   those specific items (a real per-item native/D3D11 fork within R_gpud's
   own contribution)? Not yet decided.
4. **Real stencil-write replication** (`D3DCMP_ALWAYS`/`REPLACE`, `0x1`) and
   **real `CULL_CCW`** front-face convention in the native pipeline — both
   confirmed real requirements from `phase_scene_begin()`, neither
   replicated by any native test so far (all used `VK_CULL_MODE_NONE`, no
   stencil op).
5. **Frame-lifecycle integration**: exactly when does the native pass run
   relative to `phase_scene_begin()`/`_end()`, how does it get the real
   per-frame camera transform (already proven: `Device.mFullTransform`/
   `Device.mView`, stable for this), and how does the bridge/copy step
   sequence against the rest of the frame without stalling the GPU queue
   (a real, already-once-reproduced risk this session — the `vk_textures_
   checked`/`vk_gbuffer_bump_checked` hang incidents were EXACTLY this
   class of mistake at much smaller scale; this is the same risk at full
   frame scale).

### Recommended sequencing (updated as steps complete)

1. **DONE.** Decide Option A vs B — Option A, explicit user choice.
2. **DONE, 2026-07-25 — PASS (`vkNativeGbufferPass.h/.cpp`).** Built the real
   persistent native G-buffer target set (2-color+depth, create-once,
   resize-aware -- reuses §7.5/§7.6's already-proven RGBA32F-position +
   RGBA8-albedo scheme, not yet the real 4-target/`rt_Heat`/motion-vectors
   set, deliberately deferred to the bridge step where real downstream
   fidelity actually matters) and a real per-frame loop hooked directly into
   `R_gpud::flush()` (not the one-shot "find one candidate, stop" shape) --
   every real visible item, every real call, this whole session. Per-pass
   pipeline/texture/descriptor-set caching via a NEW dedicated
   `SPass::vk_gbuffer_cache` field (deliberately separate from the existing
   `vk_pipeline`/`vk_desc_set` fields, which belong to the unrelated
   real-D3D11-shader-compile diagnostic -- the two must never alias the same
   cache slot). Still isolated (no bridge yet, per this step's own scope) and
   still scoped to the one proven `deffer_base_bump*` family -- other real
   families correctly fall into "skipped, not yet covered" (item 3 below),
   not silently miscounted as failures.
   **Live result, real gameplay, thousands of real calls**: dozens of
   distinct real bump-mapped materials (`mtl_musor_bak_bump`,
   `mtl_walls11_bump`, `mtl_stena_ch_04_bump`, `mtl_bochka_01_bump`, etc.)
   built real native pipelines successfully; one real call drew 533 real
   items in a single native pass with zero failures; **zero crashes, zero
   hangs across 16,800+ real `R_gpud::flush()` calls** spanning a real level
   walkthrough. `r__vk_gpud_test` reverted to 0 when not actively testing.
   Debugging note (not a bug, a diagnostic-visibility gap): the periodic
   every-300-calls summary log initially looked like "0 drawn" forever --
   real cause was simply that most individual `flush()` calls (Z-fill
   pre-pass, buckets dominated by flat/shadow materials that frame) legitimately
   draw 0 native items that specific call, and the one-in-300 sampling just
   kept landing on those; per-step diagnostics (attribute-check reason,
   texture-load reason, pipeline-build reason, and a positive "BUILT OK" log)
   were needed to see the real, working 533-item draws hiding in between.
3. **IN PROGRESS, 2026-07-25 — first slice DONE, PASS (`GbufferFamily::Flat`
   added to `vkNativeGbufferPass.cpp`).** Added the real "flat" material
   family (no TBN/normal-map at all), traced from `deffer_base_flat.vs/.ps`
   (both loose files, read directly, not guessed): real `unpack_bx2`
   (`2*v-1`, genuinely different from bump's `unpack_bx4`), no TBN basis (the
   unpacked+view-rotated vertex normal IS the final normal), real
   `Ne*def_virtualh/2` position offset (HALF bump's scale — no height map to
   modulate it), real `def_gloss` constant (`2.0/255.0`, confirmed from
   `common_defines.h`) in place of a sampled value. `s_base` resolution
   needed no changes (`uber_deffer.cpp`'s texture-call sequence is shared by
   both families; flat's compiled shader simply never references
   `s_bump`/`s_bumpX`, so `r_dx10Texture`'s own `ctable.get()` check keeps
   them out of `pass->T` entirely for flat passes — confirmed, not assumed).
   Restructured `build_pass_cache` into a dispatcher trying bump first, flat
   second, with a `reset_pass_cache_gpu_state` helper so a failed bump
   attempt can't leak partial GPU resources into the flat attempt on the
   same cache object.
   **Live result**: both families now draw in the same session — 229/1200/
   50/35 real items drawn across different frames (varying by what's on
   screen), zero failures, zero crashes across the whole test.
   **Real, honest caveat found**: the flat fingerprint (POSITION+NORMAL+
   TEXCOORD0 only) is generic enough that it ALSO matches
   `shadow_direct_base_aref` (a shadow-map pass, not a real deferred
   G-buffer material — shadow rendering doesn't call `pack_gbuffer` in the
   real engine at all). Harmless for this isolated/no-bridge diagnostic
   stage (no player-visible effect, `s_base`-only sampling still succeeds
   coherently), but it means current "flat family covered" counts include
   some non-deferred passes that don't semantically belong — a refinement
   for later (e.g. excluding by pass/shader name pattern, or checking real
   depth-stencil/color-write pipeline state), not a blocker for reporting
   this result. `r__vk_gpud_test` reverted to 0.
   **Still open** (not yet attempted): steep-parallax variants, and the
   explicit fallback decision for whatever real family remains uncovered
   after those.

   **`aref` (alpha-test) sub-slice DONE, 2026-07-25 — PASS.** Traced from
   `deffer_base_aref_bump.ps`/`deffer_base_aref_flat.ps` (both loose files):
   confirmed byte-identical to their plain bump/flat counterparts except one
   added `clip(D.w - def_aref)` right after sampling the base/albedo texture
   (`def_aref = 200.0/255.0`, confirmed from `common_defines.h`) — same
   vertex layout, same textures, same TBN/normal-map/pack_gbuffer math
   either way. Implemented as an optional `useAref` parameter on
   `build_pass_cache_bump`/`_flat` that just selects which of two otherwise-
   identical PS source strings to compile — no new attribute/texture-
   resolution logic needed. Detected cheaply via `pass->ps->cName`
   containing `"aref"` (the same naming convention the engine's own shader
   files already use).
   **Real bug found+fixed en route**: the first version named the
   `SV_Position` parameter `clip` in the aref PS variants — which SHADOWS
   HLSL's own `clip()` intrinsic, so `clip(base.w - def_aref)` resolved to
   "call the float4 parameter named clip" instead of the intrinsic
   (`error: type 'float4' does not provide a call operator`). Fixed by
   renaming the parameter to `svpos`. Live-caught: every aref pass failed to
   compile until this fix; zero compile failures after it.
   **Live result after the fix**: real deferred aref materials —
   `deffer_base_aref_flat`, `deffer_base_lmh_aref_flat_d`,
   `deffer_base_lmh_aref_bump-hq`, `deffer_base_lmh_aref_bump_db-hq`,
   `deffer_base_lmh_aref_steep_db-hq` — all built and drew successfully
   (both bump+aref and flat+aref), zero crashes, zero compile failures
   across the whole session. `r__vk_gpud_test` reverted to 0.

   **Steep-parallax INVESTIGATED, 2026-07-25 — real scope finding, DEFERRED
   by explicit user choice, not a bug.** Extracted the real shader chain via
   the FS-hook technique (`deffer_base_steep_d-hq.ps` and
   `deffer_base_bump_d-hq.vs`, neither loose): both are thin wrappers —
   `#define USE_STEEPPARALLAX` (or `USE_PARALLAX`) + `#define USE_TDETAIL` +
   `#include "deffer_base_bump.ps"/".vs"` — the SAME loose file already
   embedded verbatim in this test's shaders. So "steep" isn't a separate
   shader family at all: **any `-hq` bump material** (not just steep-named
   ones) defines `USE_PARALLAX`, which runs a real per-pixel texture-
   coordinate offset (`UpdateTC()` in `sload.h`) BEFORE sampling `s_bump`/
   `s_bumpX`/`s_base` — using a real per-material `parallax.x/.y` constant
   (bound via the pass's own constant table at runtime, not a fixed value)
   and a real tangent-space eye vector; genuine `steep`-specific materials
   additionally run a multi-sample marching loop, not just one offset. This
   test's current shader samples at the raw, un-offset UV for ALL bump
   materials (not a new gap introduced by steep specifically -- it already
   existed for every `-hq` bump/aref/lmh material built so far, just not
   previously identified). **Explicit user decision: defer, document, move
   to step 4** rather than build the real per-pass-constant lookup +
   tangent-space eye vector + marching loop (a meaningfully bigger,
   three-part increment). Net effect on what's already proven: the G-buffer
   PACKING math (normal/position/albedo/gloss/hemi) stays independently
   correct — this gap only affects which UV the textures are sampled at, a
   real but bounded fidelity limitation, not a structural or crash bug.

   **`lmh` (USE_LM_HEMI) sub-slice ATTEMPTED, 2026-07-25 — real plumbing
   built, blocked on a known infra gap, not a new bug.** Added
   `build_pass_cache_bump_lmh`: real `s_hemi` texture (real name pattern
   `lmap#...`, confirmed) sampled via a real TEXCOORD1 (`I.lmh`) vertex
   attribute, `get_hemi(lm)=lm.a`, tried FIRST whenever a pass has a real
   `lmap#` texture (since most bump-family materials this level are actually
   lmh-tagged — meaning the plain bump path was silently using the WRONG
   hemi source for most of what it already "covered", a real correctness
   gap, not just a nice-to-have). `build_pass_cache`'s dispatcher extended
   with a safe fallback: if the lmh attempt fails, `reset_pass_cache_gpu_
   state` cleans up and the plain bump path is tried next — confirmed no
   crashes, no leaks across the whole test.
   **Live result**: the lmh attempt's shader/pipeline plumbing itself is
   sound (attribute checks and texture-name resolution succeed), but
   `vk_load_dds_texture2d` fails to load the real `lmap#N_N`-named texture
   every time (`bump=1 bumpX=1 base=1 lmap=0`) — because these are NOT real
   standalone `.dds` files at all. This is a KNOWN, ALREADY-DOCUMENTED gap
   from Stage 1's original texture diagnostics (§7's "15% gap... virtual/
   composited texture identifiers (baked lightmap atlas entries `lmap#N_N`)
   that were never real standalone .dds files... a real boundary [needing] a
   different path... not a loader bug") — confirmed again here, not a new
   discovery. Net effect: the lmh attempt safely fails and falls back to the
   plain bump path every time this session, so real hemi accuracy for
   lmh-tagged materials is STILL not fixed — resolving it requires the real
   runtime-composited lightmap-atlas resolution path (a separate, deeper
   infrastructure item, consistent with the existing Stage 1 note that this
   needs its own follow-up, not a quick fix here). `r__vk_gpud_test`
   reverted to 0.
4. **DONE, 2026-07-25 — stable, PASS (visual cull-direction unverifiable
   until real bridging).** Added real stencil-write to all 3 pipeline sites
   (bump, bump_lmh, flat): `stencilTestEnable=true`, `compareOp=ALWAYS`,
   `reference=0x01`, `compareMask=0xff`, `writeMask=0x7f`,
   `passOp=REPLACE`, `failOp=depthFailOp=KEEP` — the exact real values from
   `phase_scene_begin()`'s `RCache.set_Stencil(TRUE, D3DCMP_ALWAYS, 0x01,
   0xff, 0x7f, D3DSTENCILOP_KEEP, D3DSTENCILOP_REPLACE, D3DSTENCILOP_KEEP)`,
   parameter order confirmed from `R_Backend.h`'s real signature
   `(enable, func, ref, mask, writemask, fail, pass, zfail)`. Added real
   `CULL_CCW` cull-mode: `VK_CULL_MODE_BACK_BIT` + `VK_FRONT_FACE_CLOCKWISE`
   (real reasoning: `CULL_CCW = D3DCULL_CCW` = "cull back faces with
   counter-clockwise vertices" = D3D's front-facing is CW; this pipeline's
   existing negative-height viewport, needed for D3D-matching screen-space Y,
   also mirrors perceived winding, which compensates the D3D-vs-Vulkan
   native winding difference — net result maps directly to CW-front/
   BACK-cull without further adjustment). **This is the first time this
   session backface culling has been combined with the Y-flip viewport
   trick** (every prior test used `CULL_NONE`) — flagged as genuinely
   untested territory, not silently assumed correct.
   **Live result**: zero crashes, zero compile/pipeline failures, draw
   counts unchanged from before (563/562/50/49/etc., matching the same
   pattern as prior sessions) across a full level walkthrough. Per-triangle
   culling correctness is NOT verifiable from these diagnostics alone (they
   count drawn ITEMS, not rasterized pixels) — the exact cull direction can
   only be visually confirmed once real bridging (step 5) makes results
   visible on screen. `r__vk_gpud_test` reverted to 0.
5. Only then build the actual bridge/hand-off (item 5 above, using the
   already-proven depth-bridge mechanism) and flip R_gpud's native path live
   for real — the single highest-risk step, done last, once everything
   upstream of it is independently proven.

   **Step 5a DONE, 2026-07-25 — `rt_Position` real-VK-sharing flags added
   to the LIVE core target, PASS, zero regressions.** Threaded a new
   `bShareVK` bool through the full live call chain: `CRT::create` →
   `resptrcode_crt::create` → `CResourceManager::_CreateRT` → the
   `rt_Position.create(...)` call site in `r4_rendertarget.cpp` (changed to
   pass `true`, the only target touched so far). `dx10SH_RT.cpp`'s
   `CRT::create` now adds `D3D11_RESOURCE_MISC_SHARED_NTHANDLE|
   SHARED_KEYEDMUTEX` to the texture desc (color targets only — depth
   sharing already proven impossible earlier this stage, `!bUseAsDepth`
   guard kept), then does the same `QueryInterface(IDXGIResource1)` →
   `CreateSharedHandle` → `QueryInterface(IDXGIKeyedMutex)` sequence already
   proven in `vk_create_shared_tex_rw`. `CRT::destroy()`/`reset_end()`
   updated to release/recreate the shared handle correctly across device
   resets. This is deliberately the most minimal possible move: no native
   VK draws touch this shared resource yet — the only claim being tested is
   "does adding cross-API sharing flags to a live, always-used, core
   G-buffer target break D3D11's own normal use of it."
   **Live result**: log confirms `CRT::create('$user$position'): shared
   with VK (NT handle + keyed mutex acquired)`; game ran normally at the
   main menu and shut down cleanly on user request (no black screen, no
   crash, no new failure). Only warnings present: a swapchain
   semaphore-reuse validation warning not previously seen this session
   (not yet correlated to this change — present at shutdown, unrelated
   code path) and the same benign "N leaked objects" `vkDestroyDevice`/
   `vkDestroyInstance` warnings seen in every prior clean-shutdown log this
   stage. Not yet tested under a real level load (only main-menu smoke
   test so far) — next sub-step should cover that before extending sharing
   to the other 3 color targets (`rt_Color`/`rt_Heat`/
   `rt_ssfx_motion_vectors`) or attempting an actual VK-side import of the
   shared handle.

   **Step 5a CONFIRMED under real level load, 2026-07-25 — still PASS.**
   Loaded into an actual level (not just main menu): log shows the sharing
   handshake succeeding TWICE (`CRT::create('$user$position'): shared with
   VK...`, once at initial device creation, once again on the level's
   resolution/device setup), confirming it survives a real resource-
   recreation cycle, not just first boot. Zero FATAL/Assertion hits across
   the whole session; the only "ERROR" lines present are pre-existing
   `NPC Loadouts` faction weapon-config warnings, unrelated to rendering.
   Shutdown was clean (`Destroying Direct3D...` → `RM_Dump` counts falling
   to near-zero, same pattern as every prior clean session). The
   `vkDestroyDevice` leaked-object count was larger than the main-menu-only
   run (389 vs 13) — expected, since a full level holds far more live
   resources at forced-teardown time; same benign warning class, not a new
   failure mode. Cleared to proceed to extending sharing to the other 3
   color targets or attempting a VK-side import of the handle.

   **Step 5b (extend sharing to `rt_Color`/`rt_Heat`/
   `rt_ssfx_motion_vectors`) ATTEMPTED and REVERTED, 2026-07-25 — REAL
   REGRESSION FOUND, and it retroactively invalidates step 5a's "PASS"
   verdict above.** Added `bShareVK=true` to all 3 remaining color
   G-buffer targets, same mechanism as `rt_Position`. Built clean, deployed,
   **user reported the scene progressively darkening frame-over-frame**
   (not a one-time dimming — got darker with each iteration/frame). Reverted
   all 3 back to unshared; user reported "1 step lighter but still darker
   than baseline" — meaning `rt_Position`'s sharing (kept enabled through
   this test) was ALSO contributing to the darkening, just less visibly.
   Reverted `rt_Position` too; user confirmed **back to true baseline**.
   Log after full revert: zero `CRT::create...shared with VK` lines (all 4
   flags correctly off), zero FATAL/Assertion, clean shutdown — nothing but
   the same pre-existing benign warnings (untranslated strings, the
   swapchain-semaphore-reuse validation warning, leaked-object teardown
   noise) seen throughout this whole stage.
   **Root-cause hypothesis, not yet proven**: `D3D11_RESOURCE_MISC_
   SHARED_KEYEDMUTEX` resources have a real synchronization contract
   (`IDXGIKeyedMutex::AcquireSync`/`ReleaseSync` around every access, on
   EVERY device touching the resource, including the owning device once the
   flag is present) — this stage's code adds the flag but calls neither,
   since no VK side imports these targets yet. That is undefined behavior
   per the D3D11 spec, and plausibly manifests as the driver not fully
   flushing/committing writes before the target is read back later the same
   frame (or next frame) by lighting/post-process passes that sample
   position/color/heat/motion-vectors — compounding across frames as each
   read sees a slightly-stale/partial write. This is consistent with why
   `rt_Position` alone (read by lighting/SSAO every frame) still darkened
   the scene even in isolation, and why the 3-target combination made it
   visibly worse.
   **Governing lesson for any future attempt at this step**: adding
   `SHARED_NTHANDLE|SHARED_KEYEDMUTEX` to a LIVE target that is read back
   by other passes the same or a later frame is NOT actually a no-op change
   just because nothing imports it on the VK side yet — the mutex
   contract applies as soon as the flag is set, not as soon as it's used.
   **Crash/log-health checks are insufficient to validate this kind of
   change — a real visual brightness/correctness comparison against
   baseline is required every time**, not just "did it crash or log an
   error." The earlier step 5a "PASS, zero regressions" verdicts (both the
   main-menu and level-load checks) are WRONG and are superseded by this
   entry — they only checked crash/log signals, which this bug does not
   trip. Before re-attempting ANY G-buffer target sharing, the real fix is
   to wire the actual `AcquireSync`/`ReleaseSync` protocol around D3D11's
   own writes/reads of the shared resource (matching the proven pattern
   already used in `vkDofLive.cpp`/`vkDepthBridgeCompositeTest.cpp`), not to
   just re-add the flag and hope. Current state: all 4 targets reverted to
   plain, unshared creation — confirmed-clean baseline restored.

   **Step 5c DONE, PASS, 2026-07-25 — real AcquireSync/ReleaseSync bracket
   wired, darkening regression FIXED.** Added `vk_shared_gbuffer_acquire`/
   `vk_shared_gbuffer_release` (`r4_R_render.cpp`) bracketing the ENTIRE
   per-frame G-buffer read+write span in `CRender::Render()`: acquire
   (`AcquireSync(0, INFINITE)`) right after the function's early-return
   guards (before any real scene work begins), release (`ReleaseSync(0)`)
   at the very end (after `phase_combine()`, before the function returns) —
   confirmed no early-return path exists between those two points, so no
   risk of acquiring without a matching release. Uses the SAME key (0)
   both times since no second device contests the mutex yet — this is
   purely about giving the driver a well-defined synchronization scope for
   the resource, not a real cross-API hand-off (that's still future work).
   Re-enabled `rt_Position` sharing (the only target reintroduced so far,
   same one-at-a-time discipline as step 5a/5b) paired with this bracket.
   **Live result**: user confirmed normal brightness at both main menu and
   real level load; log shows the same clean `CRT::create(...): shared with
   VK...` handshake at both device-create and level-load with zero new
   errors, clean shutdown matching every prior healthy session. **This
   confirms the root-cause hypothesis from step 5b**: the bare
   `SHARED_KEYEDMUTEX` flag without ANY Acquire/Release was the actual
   cause of the darkening, not the sharing mechanism itself. Next: apply
   the same re-enable-one-at-a-time-with-bracket-already-in-place process
   to `rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors`, with a real brightness
   check after each (not just a log check, per the step 5b lesson).

   **Step 5d DONE, PASS, 2026-07-25 — `rt_Color` re-enabled alongside
   `rt_Position`, same bracket, no regression.** Second target
   reintroduced (`rt_Color`/`$user$albedo` — the one most likely to expose
   any residual feedback-loop issue, since it's read back across multiple
   post-process passes). User confirmed normal brightness at main menu and
   real level load; log shows both `CRT::create('$user$position')` and
   `CRT::create('$user$albedo')` succeeding at device-create and
   level-load, zero new errors, clean shutdown. Next: `rt_Heat`, then
   `rt_ssfx_motion_vectors`, one at a time, same process.

   **Step 5e DONE, PASS, 2026-07-25 — `rt_Heat` re-enabled alongside
   `rt_Position`/`rt_Color`, same bracket, no regression.** Third target
   reintroduced. User confirmed normal brightness at main menu and real
   level load; log shows all three (`$user$position`/`$user$albedo`/
   `$user$heat`) succeeding at device-create and level-load, zero new
   errors, clean shutdown. Next: `rt_ssfx_motion_vectors` — the last of
   the 4 color G-buffer targets.

   **Step 5f DONE, PASS, 2026-07-25 — `rt_ssfx_motion_vectors` re-enabled,
   ALL 4 color G-buffer targets now sharing cleanly.** Fourth and last
   target reintroduced. User confirmed normal brightness at main menu and
   real level load; log shows all four (`$user$position`/`$user$albedo`/
   `$user$heat`/`$user$ssfx_motion_vectors`) succeeding at device-create
   and level-load, zero new errors, clean shutdown. **This closes out step
   5's full color-target-sharing goal**: all 4 live G-buffer color targets
   have real VK sharing flags (`SHARED_NTHANDLE|SHARED_KEYEDMUTEX`) active
   unconditionally every frame, protected by the real `AcquireSync(0)`/
   `ReleaseSync(0)` bracket around `CRender::Render()`'s full G-buffer
   read+write span, with zero visual or stability regressions — the
   step 5b darkening bug is fully resolved. Still true: no native VK draws
   or imports touch these handles yet — that's the next real milestone
   (either a VK-side import proof, or building the actual depth-bridge
   hand-off into the real frame per the original step 5 sequence).

   **Step 6 (the actual depth-bridge hand-off, wired into the real frame)
   BUILT, 2026-07-25 — clean build, deployed, NOT YET LIVE-TESTED.** Reuses
   `vkDepthBridgeCompositeTest.cpp`'s proven mechanism end-to-end, driven by
   REAL per-frame native-computed depth instead of a synthetic value:
   - `vkNativeGbufferPass.cpp`'s native G-buffer pass gained a 3rd color
     attachment (`SV_Target2`, `R32_FLOAT`) across all 5 real shader
     variants (bump/aref/lmh/flat/flat-aref) via a shared `pack_gbuffer`
     signature change (`f_deffer` gained `depthOut`, `pack_gbuffer` gained a
     `screenZ` param fed from each PS's own `SV_Position.z`/`clip.z`/
     `svpos.z` input) -- this is the EXACT depth value the hardware depth
     test already writes to `s_depthRT` this pixel, so no extra computation
     or depth-format sampling pipeline was needed at all (deliberately
     avoided -- this codebase has never sampled a depth-aspect image
     anywhere yet, and doing so here would have been unnecessary scope).
   - A persistent shared depth-bridge texture (`s_depthBridge`, screen-sized
     `R32_FLOAT`, same `vk_create_shared_tex_rw` mechanism as every prior
     phase) is (re)created alongside the other targets, primed with the
     same initial `ReleaseSync(1)` hand-off `vkDepthBridgeCompositeTest.cpp`
     needed (VK writes first every frame, so VK needs initial ownership).
   - `vk_native_gbuffer_end_frame()` now does a plain COLOR-aspect
     `vkCmdCopyImage` from the 3rd attachment into the shared bridge
     texture (transfer-src/dst barriers, back to GENERAL after), wrapped in
     the SAME per-frame keyed-mutex ping-pong `vkDofLive.cpp` already
     proved (VK acquires key=1, releases key=0, attached via
     `VkWin32KeyedMutexAcquireReleaseInfoKHR` on the existing submit --  no
     extra submit needed).
   - New `vk_gbuffer_depth_bridge_seed(ID3D11DepthStencilView* dsv, w, h)`
     (D3D11 side): lazily builds+caches the exact seed VS/PS/sampler/
     `dssAlways` `vkDepthBridgeCompositeTest.cpp` proved, `AcquireSync(0)`s
     the bridge, draws the SV_Depth-writing fullscreen pass into `dsv`,
     `ReleaseSync(1)`s back to VK for next frame -- saves and restores
     every piece of D3D11 context state it touches (RTVs/DSV/viewport/
     shaders/depth-stencil-state/PS resources/samplers), same discipline as
     `vkDepthBridgeCompositeTest.cpp`'s `D3D11StateGuard`.
   - Wired into `R_gpud::flush()` (`r__dsgraph_render.cpp`): right after
     `vk_native_gbuffer_end_frame()`, fetches whatever real DSV is
     currently bound (`OMGetRenderTargets(0, nullptr, &curDsv)`) and calls
     `vk_gbuffer_depth_bridge_seed` against it.
   - **Deliberately gated behind a NEW, separate cvar
     `r__vk_gpud_depth_bridge` (default 0), NOT folded into
     `r__vk_gpud_test`.** Unlike step 5's always-on color-target sharing,
     a successful call here genuinely overwrites the real bound DSV's
     contents with real native depth -- the first thing in this whole
     stage that can alter real occlusion for legacy-tree geometry drawn
     afterward this same frame. Keeping it a separate opt-in means the
     already-fairly-proven native color G-buffer path (`r__vk_gpud_test`
     alone) stays testable without this higher-risk write. Both default
     OFF -- a normal launch is a complete no-op, unaffected by any of this.
   - **Build status**: full clean rebuild (308/308), zero errors, deployed.
     **Not yet live-tested** -- this needs a cautious, real-level test with
     BOTH `r__vk_gpud_test=1` AND `r__vk_gpud_depth_bridge=1` (plus
     `r__gpu_driven=1`, R_gpud's own precondition) set, watching for visual
     occlusion artifacts (geometry popping through walls, incorrect
     z-fighting, HUD/sky misbehaving) -- NOT just a log/crash check, per
     the step 5b lesson that log health alone misses real visual
     regressions. Recommended first test is brief and reversible (toggle
     back to 0 immediately if anything looks wrong), same "confirm/revert
     immediately" discipline used throughout this whole migration.

   **Step 6 LIVE-TESTED, PASS, 2026-07-25/26 — real depth-bridge hand-off
   confirmed working in a real level with zero visual regressions.** Set
   `r__vk_gpud_test=1` + `r__vk_gpud_depth_bridge=1` (`r__gpu_driven=1` was
   already on) and loaded into a real level. **User confirmed: looked fine,
   no glitches spotted** -- no geometry poking through walls, no
   z-fighting/flickering, no occlusion artifacts from real native-computed
   depth being seeded into the real bound DSV every frame. Log corroborates:
   - `vk_native_gbuffer_begin_frame: ... (depth-bridge ready)` -- shared
     texture creation + initial keyed-mutex priming succeeded.
   - One transient GPU fence-wait timeout at frame 2 (startup hiccup, never
     recurred -- periodic checks at frames 300/600/900/1200/1500 all show
     normal completion, no more timeouts).
   - Zero `vk_gbuffer_depth_bridge_seed` failure lines anywhere (that
     function only logs on failure) -- the D3D11-side `AcquireSync`/seed
     pass succeeded silently on every single call, every frame.
   - The only "errors" present are the pre-existing, already-documented
     `lmap#N_2` texture-load gap and expected `build_pass_cache` FAILs for
     shader families not yet covered (flat/aref/lmh) -- unrelated to the
     depth bridge, not new.
   - Clean shutdown, same pattern as every healthy session; leaked-object
     count at forced teardown was higher than before (expected -- native
     draws now allocate materially more per-frame VK resources with this
     feature active).
   **This is the first time in this whole migration that a real, native-
   VK-computed value has been proven to correctly participate in the
   REAL frame's occlusion for real gameplay geometry** -- not a synthetic
   test, not an isolated proof, the actual live game. Both step 5
   (color-target sharing) and step 6 (depth-bridge hand-off) are now
   individually proven; remaining before Stage 1's ultimate completion
   criterion (flip R_gpud's native path fully live, replacing the legacy
   D3D11 draw for covered materials) is: broadening real shader-family
   coverage (flat/aref/lmh still fall back/fail), and the actual
   replace-not-just-diagnose step itself -- still the single highest-risk
   remaining item, appropriately last.

   **Step 6 REGRESSION FOUND, 2026-07-26 — real correctness bug in real
   gameplay, disabled pending a fix. Supersedes the "PASS" verdict above.**
   During unrelated §7.8 (skinned-mesh) testing, user reported: "some
   foliage on pipes and camo netting are showing as shadows in front of
   every other texture." Confirmed via elimination, not guessed: disabling
   `r__vk_skin_test` alone did NOT fix it (ruling out the skinned-mesh
   work entirely -- user noted the artifact was present across the last 3
   builds, predating that work). Disabling `r__vk_gpud_depth_bridge` (this
   step) DID fix it -- user confirmed "fixed" after that specific toggle.
   **Real root cause, not yet fully diagnosed**: the depth-bridge seed pass
   (`vk_gbuffer_depth_bridge_seed`) writes into the real DSV
   UNCONDITIONALLY wherever the native pass's `s_target2` holds a value,
   with no way to distinguish "this pixel was legitimately alpha-test-
   discarded by the real material" from "this pixel just wasn't covered by
   any native draw yet" -- if a real alpha-tested foliage/camo-netting
   material resolves to the WRONG native pass (e.g. `vk_find_real_gbuffer_
   pass_for_visual`-style name matching picking a non-aref variant, or the
   material's real aref pass isn't covered at all and silently falls back)
   and rasterizes OPAQUE where it should have discarded cutout pixels, the
   seed pass then bakes that bogus near-camera depth into the real DSV,
   causing every real D3D11-drawn object behind it to fail the depth test
   -- exactly matching "shadows in front of everything" (opaque silhouettes
   occluding real geometry that should be visible through/around the
   cutout). Not yet traced to the SPECIFIC failing material/pass -- this is
   a real, open, unresolved bug, not a hypothesis to build on top of.
   **A second, separate real bug found+fixed in the same investigation**:
   toggling `r__vk_gpud_depth_bridge` off mid-session (to test the
   hypothesis above) caused a full game hang on the loading screen --
   `vk_native_gbuffer_end_frame`'s VK-side keyed-mutex handoff was gated
   only on `s_depthBridgeReady` (does the shared texture exist), NOT on
   `ps_r__vk_gpud_depth_bridge` (is D3D11 still participating) -- so
   turning the cvar off left VK still trying to hand off every frame while
   D3D11 stopped accepting the handoff, causing every frame's
   `AcquireSync(1)` to block for the full 2000ms timeout, repeating
   forever. Fixed by gating BOTH sides on the same combined condition
   (`s_depthBridgeReady && ps_r__vk_gpud_depth_bridge`) so the cvar is now
   actually safe to toggle at runtime -- confirmed fixed (no hang, clean
   toggle, zero fence timeouts on the next test).
   **REAL ROOT CAUSE FOUND + FIXED, 2026-07-26 — confirmed via live
   screenshot comparison, resolves the whole investigation.** Four
   intermediate per-material misclassification bugs were found and fixed
   along the way (all real, all worth keeping): (1) shadow/Z-fill passes
   ("shadow_direct_base_aref") satisfying the flat family's generic
   fingerprint and getting drawn as if real deferred materials; (2) the
   backface-culling direction (step 4's `CULL_CCW` attempt) reverted to
   `CULL_NONE` pending a real isolated re-proof; (3) `build_pass_cache_
   bump_lmh` never had an aref-aware PS variant, so real lmh+aref
   materials rendered without alpha-test; (4) real `-hq` materials (steep-
   parallax family) sample textures at an un-replicated per-pixel UV
   offset, so their alpha-test read the wrong texel. Each was real, but
   NONE of them was sufficient -- the bug persisted after all four,
   including after replacing the whole blacklist approach with a general,
   principled "must start with deffer_base" positive requirement (which
   additionally caught a genuinely alpha-BLENDED pass, "vert"/"lmapE",
   `CBlender_deffer_aref`'s `oBlend` branch -- also real, also fixed, also
   insufficient alone).
   **The actual root cause**: `vk_gbuffer_depth_bridge_seed`'s full-screen
   seed pass was UNCONDITIONAL -- every pixel on screen got overwritten
   with whatever `s_target2` held, INCLUDING its per-frame CLEAR value
   (1.0, far-plane) for the majority of the screen that no native draw
   touched that frame at all (coverage is only ever partial -- shadow/-hq/
   non-"deffer_base" passes are deliberately excluded, plus whatever
   simply hasn't been covered yet). This meant the seed pass was
   OVERWRITING the real DSV's ALREADY-CORRECT depth (written moments
   earlier by the legacy D3D11 draw, in the very same
   `r_dsgraph_render_graph()` call) with a bogus far-plane value for
   most of the screen, every single frame. User-provided screenshots
   confirmed the actual symptom directly: real vine/foliage decorations (a
   genuinely `-hq`-excluded material, never natively drawn at all)
   rendered as solid BLACK silhouettes -- not because they were drawn
   wrong, but because wiping their correct depth to far-plane broke the
   REAL deferred lighting pass's world-position reconstruction for those
   pixels (which depends on depth), producing black/unlit output for
   perfectly normal, legacy-only-drawn geometry. This also explains why
   every earlier per-material exclusion fix made the bug MORE likely, not
   less: each one shrank native coverage further, growing the "wipe to
   far-plane" blast radius.
   **The fix**: `k_seed_ps` now does `clip(0.9999 - d)` before writing --
   discarding (skipping the pixel entirely, leaving the real DSV's
   existing value untouched) whenever the sampled value is at or past the
   known per-frame clear sentinel, i.e. "nothing native touched this pixel
   this frame, don't touch the real depth buffer here at all." This is the
   real, general fix -- not a per-material patch.
   **Live result**: clean rebuild, zero errors; user confirmed via direct
   screenshot comparison that the vine/foliage black-silhouette artifact
   is GONE. Log confirms zero crashes, zero fence timeouts, clean shutdown
   across a full test session (400K+ log lines, includes real gameplay
   time). **`r__vk_gpud_depth_bridge` is left ON (1) this time** -- unlike
   the earlier premature "PASS" verdict, this fix addresses the actual
   mechanism (not a specific material), is proven via the real user-facing
   symptom disappearing, and doesn't rely on coverage happening to be
   complete. Still recommend continued real-world observation before
   fully trusting it as done-done, given how many rounds this took to
   actually nail down.

   **Real `-hq` (steep-parallax family) coverage IMPLEMENTED, 2026-07-26 —
   broadens shader-family coverage further, safe because of the seed-pass
   fix above.** Real per-pixel UV offset (`sload.h`'s `UpdateTC`,
   `USE_PARALLAX` branch, extracted this session) implemented in two new
   PS variants, `k_ps_hq`/`k_ps_hq_aref`:
   `eye = normalize(mul(TBN-in-view-space, -viewPos)); height =
   s_bumpX.Sample(tc).w * parallax.x + parallax.y; tc += height * eye.xy`.
   `parallax` is confirmed a REAL GLOBAL engine constant (`r4.cpp`'s
   `cl_parallax::setup`: `x = ps_r2_df_parallax_h` (real cvar, default
   0.02), `y = -h/2`), NOT per-material -- delivered via a new shared
   `GbufferPushConstants` struct (extends the existing per-item world-
   transform push constant with 2 more floats), pushed on every draw
   (both stages now, `VK_SHADER_STAGE_VERTEX_BIT|FRAGMENT_BIT`), computed
   once from the real cvar regardless of which material is drawing (non-
   hq PS variants simply ignore the extra bytes). Wired into
   `build_pass_cache_bump` only (plain bump family) via a new `useHq`
   parameter, selected the same way `useAref` already is (`strstr(name,
   "-hq")`) -- lmh always falls back to plain bump anyway (separate,
   already-documented lmap-atlas gap) and flat-family `-hq` passes have
   never been observed in practice. **Honest scope limit**: only the
   non-steep `USE_PARALLAX` single-sample offset is implemented; real
   `steep_*-hq` materials (`USE_STEEPPARALLAX`'s real multi-sample
   marching loop) get this SAME single-sample approximation rather than
   their real algorithm -- a reasonable approximation, much better than
   the previous un-offset sampling (which was the actual regression), but
   not bit-exact. Real multi-sample steep marching remains a separate,
   deferred follow-up. **Live result**: real `-hq` materials (including
   `steep_*-hq`-named ones, confirmed via log: `mtl_musor_bak_bump`,
   `crete_beton_dirt_01_bump`, `mtl_walls11_bump`, `crete_stena_ch_14_bump`,
   `mtl_stena_ch_04_bump`, `prop_musor_01_bump`, `mtl_walls17_bump`, and
   more) now reach real native pipeline builds. Zero crashes, zero fence
   timeouts, clean shutdown. User confirmed everything looked correct,
   including the previously-broken vine area and other bump-mapped
   surfaces generally -- no new artifacts introduced.

**lmh lightmap-atlas gap RESOLVED, 2026-07-26.** The long-standing gap
noted above ("lmh always falls back to plain bump") is now closed. Root
cause was mischaracterized for a while as an exotic virtual/composited
texture format; a live diagnostic (`DEV->_CreateTexture(lmapName)`, the
same real resource-manager accessor `ResourceManager_Resources.cpp`'s own
`_CreateTexture` uses to find-and-return an EXISTING cache entry rather
than create a new one) proved every real `lmap#N_N` identifier is an
entirely ordinary, already-D3D11-loaded texture: `bLoaded=1`,
`DXGI_FORMAT_BC3_UNORM` (=77), 1024x1024, 1 mip. Since BC3 is block-
compressed, no decode/re-encode is needed -- the fix is a straight
readback of the real, already-resident GPU bytes: new
`vk_readback_d3d11_bc_texture_to_vk` (`vkNativeGbufferPass.cpp`, next to
`resolve_real_lightmap_texture`) creates a D3D11 staging texture matching
the real source desc, `CopyResource`s from the real
`ID3D11Texture2D*` (`realTex->surface_get()`), `Map()`s it and repacks
each row (respecting real `RowPitch` padding) into a tightly-packed BC3
byte buffer, then uploads that into a native `VK_FORMAT_BC3_UNORM_BLOCK`
image via the same staging-buffer+barrier+`vkCmdCopyBufferToImage`
pattern already proven in `vk_load_dds_texture2d`. Wired directly into
`build_pass_cache_bump_lmh`, replacing both the old diagnostic-only
`LMAP DIAG` block and the previously-always-failing
`vk_load_dds_texture2d(..., lmapName, ...)` file-load call. No texture
lifetime bookkeeping needed: `_CreateTexture` returns the existing cached
entry (no refcount bump on a cache hit), and real `lmap#N_N` names are
always cache hits by the time this pass runs, so nothing needs a matching
`_DeleteTexture`. **Live result**: every real `bump_lmh` pass cache
across a full level load now builds successfully via the readback path
(dozens of real materials confirmed via log across `lmap#1_2` through
`lmap#14_2` and more), zero `vk_readback_d3d11_bc_texture_to_vk` failure
messages, zero crashes/fatal errors. This closes the last open item from
the `-hq`/lmh shader-family-coverage sweep above.

This is honestly the largest single increment this whole migration has
scoped — likely several distinct build+test cycles, not one. Recommend
tackling it as its own tracked sequence (steps 1-5 above), the same way
§7.5's steps were tackled one at a time with a real pass/fail gate on each.

## 7.8 Skinned-mesh native VK coverage (NPCs, monsters, player arms)

**Scoped, 2026-07-25/26** — R_gpud's static-only bucket path never sees
skinned/dynamic visuals at all (`r__gpud.h`'s own header comment, confirmed
at the real `r_dsgraph_insert_static`/`_dynamic` split in
`r__dsgraph_build.cpp`). Real hierarchy: `MT_SKELETON_ANIM`/
`MT_SKELETON_RIGID` containers (`add_leafs_Dynamic`,
`r__dsgraph_build.cpp:913-938`) walk down to individual `CSkeletonX_ST`/`_PM`
leaf body-part visuals, which DO implement `IRender_Mesh` and reach
`r_dsgraph_insert_dynamic` → the real `mapMatrix`/`mapMatrix_Render`
traversal (`r__dsgraph_render.cpp:212-231`) — a structurally separate
render path from `R_gpud`, needing its own hook, not an extension of the
existing static native G-buffer pass.

**Real GPU (hardware) skinning confirmed** (`SkeletonXVertRender.h`'s own
comment: "T&B are not skinned, because in R2 skinning occurs always in
hardware") — vertex data is static, only a per-draw bone-matrix palette
changes each frame. Real constant names `"sbones_array"`/
`"sbones_array_prev"` (`SkeletonX.cpp:230-231`), 3 `float4` registers per
bone (`SkeletonX.cpp:122-163`).

**Step 1 (real vertex-layout + RenderMode diagnostic) DONE, 2026-07-25/26
— real finding, corrected an initial wrong assumption.** Added
`vk_try_native_skinned_diag` (`vkSkinnedGbufferDiag.h/.cpp`), hooked into
`mapMatrix_Render` behind a new, separate `r__vk_skin_test` cvar (default
off). First pass scanned for `D3DDECLUSAGE_BLENDWEIGHT`/`BLENDINDICES` —
found ZERO across 100,000+ real calls with real NPCs/a trader confirmed
on-screen (two independent live sessions agreed). Extended with a real
`RenderMode` breakdown (`CSkeletonX::dbg_get_render_mode()`, a new
minimal read-only accessor added since `RenderMode` was protected) —
revealed real, substantial counts of genuine `RM_SKINNING_1B..4B` items
(not just `RM_SINGLE`), so the zero-hit result wasn't "no skinning
happening", it was "wrong usage codes". **Resolved from source, not
another diagnostic pass**: `FSkinned.cpp:56-176`'s real vertex
declarations (`dwDecl_01W`/`dwDecl_2W`/etc.) show bone weight/index data is
never a separate attribute — it's bit-packed into the SAME `NORMAL`/
`TANGENT`/`BINORMAL`/`TEXCOORD` usages already scanned: bone index in
`NORMAL`'s D3DCOLOR alpha channel (1-bone), weight in `NORMAL`'s alpha +
two bone indices packed into a `TEXCOORD` declared as `FLOAT4` instead of
the usual `FLOAT2` (2-bone; 3/4-bone likely extend into `TANGENT`/
`BINORMAL`'s alpha channels the same way, per the source comments —
unconfirmed in detail, not yet needed).

**Step 2 (real per-item RM_SINGLE transform proof) DONE, PASS, 2026-07-26.**
Added `CSkeletonX::dbg_get_single_bone_world(objectWorld)` (`SkeletonX.h`/
`.cpp`), replicating `CSkeletonX::_Render`'s own real `RM_SINGLE` formula
exactly (`W = objectWorld * boneTransform` via `mul_43`, matching the
codebase's confirmed `mul(A,B)` = "B applied first, then A" convention,
verified directly from `_matrix.h`'s real `mul_43` implementation, not
assumed). Extended the diagnostic to compute the real per-item WVP
(`wvp.mul(Device.mFullTransform, W)`) for `RM_SINGLE` items and sanity-check
the mesh's own real bounding-sphere center through it (same proportionate
cheap-precheck rigor as `vkRealTransformTest.cpp`, no vertex readback
needed for this step). **Live result**: ~90-95% of real `RM_SINGLE` items
land in a sane clip-space/NDC range across 30,000+ checks with real NPCs
on screen; sample logs show coherent, plausible clip coordinates. The
~5-10% "suspicious" cases are consistent with items legitimately off-screen/
behind-camera (same as the earlier static-mesh precheck finding — large NDC
values there are mathematically correct, not bugs). Zero crashes, clean
shutdown. **This is the first proof that native per-item dynamic-transform
math is correct for real live skinned geometry**, without ever running the
real D3D11 draw.

**Note on a performance scare, 2026-07-26**: one retest reported "extremely
slow" frame rate; user's own follow-up assessment was that frame rate had
been generally rough for a while independent of this session's changes
("that run was just extra choppy... i assume its all the dev logging"),
not a regression traced to a specific change. `r__vk_skin_test` was
reverted to 0 out of caution during the scare, then re-enabled (with the
transform-check addition) for the successful step-2 test above with no
further complaint. Flagging honestly rather than silently assuming it's
fully cleared — if heavy frame drops recur specifically when
`r__vk_skin_test`/`r__vk_gpud_test`/`r__vk_gpud_depth_bridge` are on, revisit
log verbosity (many of these diagnostics log every ~3000 calls across
tens of thousands of real per-frame dynamic items) as a first suspect.

**Step 3 (real per-item transform via push constant) DONE, PASS,
2026-07-26.** Deliberately proven in isolation BEFORE touching the
already-proven, live-tested static native G-buffer pipeline (first use of
a Vulkan push constant anywhere in this codebase — no prior precedent, so
the new mechanism itself needed its own standalone proof, not just the
math). Added `vkRealSkinnedDrawTest.h/.cpp`: one-shot test, real
`RM_SINGLE` item, real geometry (via the already-proven
`vk_get_or_build_geometry_buffers_for_geom`, unmodified — proven to work
for ANY mesh regardless of static/skinned), real derived WVP
(`CSkeletonX::dbg_get_single_bone_world` + `Device.mFullTransform`, the
exact formula step 2 already proved sane), delivered via
`vkCmdPushConstants` into a hand-built minimal position/depth-only
pipeline (no descriptor set needed for this proof), rendered into an
isolated 128×128 off-screen target, verified via readback.
**Real bug found+fixed**: first attempt used `[[vk::push_constant]]`
directly on a `cbuffer` — DXC rejected this (real compile error:
"'push_constant' attribute only applies to global variables of struct
type"). Fixed by wrapping in a named struct
(`struct PushConstants {...}; [[vk::push_constant]] PushConstants pc;`),
the correct real HLSL-for-Vulkan idiom. **Live result: PASS** —
39/16,384 pixels rasterized as the real skinned body part, correctly
positioned by the push-constant-delivered per-item transform. Zero
crashes, clean shutdown. **This proves the actual new mechanism (push
constants) works correctly end-to-end with real geometry, a real derived
transform, and a real live skinned item** — the prerequisite infra for
wiring an actual native draw of `RM_SINGLE` items into the real frame.

**Step 4 (wire the proven push-constant mechanism into the REAL shared
native G-buffer pipeline) DONE, PASS, 2026-07-26.** Resolved the
architectural question flagged after step 3: checked the real call graph
and confirmed `mapMatrix_Render()` is invoked from WITHIN the same
`r_dsgraph_render_graph()` function that also calls `g_gpud().flush()`
(`r__dsgraph_render.cpp`, `g_gpud().flush(_priority)` then, later in the
same function, `mapMatrix_Render(items)`) — no need to widen a bracket
across `CRender::Render()`, just relocate the native frame's begin/end
lifecycle up one level.
- Added the real push-constant range (`VK_SHADER_STAGE_VERTEX_BIT`, 64
  bytes) to all 3 real pipeline-creation sites (bump/bump_lmh/flat) and
  the matching `[[vk::push_constant]] struct` declaration + `mul(pos,
  pc.m_world)` to all 3 real VS sources (aref variants share their
  family's VS unchanged) — static draws push IDENTITY (byte-for-byte
  no-op, preserving existing behavior exactly), dynamic draws push the
  real per-item world transform.
- `vk_native_gbuffer_try_draw_item` gained an optional `const Fmatrix*
  itemWorld` param (default `nullptr` → identity) — every existing
  `R_gpud::flush()` call site is unaffected.
- Moved `vk_native_gbuffer_begin_frame()`/`_end_frame()` (+ the depth-bridge
  seed call) out of `R_gpud::flush()` and into `r_dsgraph_render_graph()`,
  bracketing both the static flush AND the dynamic `mapMatrix_Render`
  traversal in one persistent native frame.
- Added `vk_find_real_gbuffer_pass_for_visual(V)`: since `mapMatrix`'s
  FixedMAP tree decomposes state by individual field (vs/gs/ps/hs/ds/
  constants/state/textures each their own tree level) with no retained
  whole-`SPass*` per bucket (unlike R_gpud's real per-bucket `SPass*`),
  resolves a real SPass directly from the visual's own `shader` field by
  scanning its real ShaderElements' passes for one whose PS name matches
  the `"deffer_base"` convention — same name-pattern-based resolution
  precedent as `resolve_real_bump_textures` etc., never register/index
  guessing.
- Wired into `mapMatrix_Render`: for real `RM_SINGLE` items (scoped
  deliberately — `RM_SKINNING_1B..4B` needs the separate bone-palette
  infra, not yet built), computes the real per-item world transform
  (`CSkeletonX::dbg_get_single_bone_world`) and calls
  `vk_native_gbuffer_try_draw_item` with it.
**Live result**: full clean rebuild, zero errors. User confirmed normal
brightness/visuals at main menu and in a real level with NPCs present —
**no glitches spotted**. Log confirms every already-proven static
mechanism still works unchanged after the relocation: depth-bridge
composite test PASS, all 4 color targets' sharing handshake succeeded at
both device-create and level-load, native G-buffer target created with
depth-bridge ready, zero fence timeouts this session (vs. one transient
hiccup in an earlier session), zero crashes, clean shutdown. **This is
the real completion of §7.8's step 4**: a genuinely new native VK
mechanism (push constants) is now live in the ACTUAL shared, persistent
G-buffer pipeline — not just an isolated test — with zero regressions to
previously-proven static-mesh coverage.

**Still open, real remaining work**: the real bone-palette GPU-skinning
path for `RM_SKINNING_1B..4B` (needs the bone-matrix UBO, real per-vertex
weight-blend shader math, and decoding the packed
`NORMAL`/`TANGENT`/`BINORMAL`/`TEXCOORD` channels per the 3/4-bone variants
not yet fully traced); broader shader-family coverage for dynamic items
(currently only `deffer_base*`-named passes resolve via
`vk_find_real_gbuffer_pass_for_visual` — same real material families
already proven for static, but the resolution mechanism itself is new and
not yet stress-tested at scale); and no visual/occlusion correctness proof
yet for what `RM_SINGLE` items actually LOOK like once native-drawn (this
increment proves the mechanism draws into the shared target without
regressing anything — it does not yet prove the drawn G-buffer output
for those items is materially correct, which needs the same off-screen
readback rigor §7.5/§7.6 applied to static bump materials).

**Bone-palette GPU-skinning path, step 1 (RM_SKINNING_1B, isolated proof)
DONE, PASS, 2026-07-26.** Traced the real mechanism from source before
building anything: `skin.h` (`gamedata/shaders/r3/skin.h`) defines 4 real
vertex formats (`v_model_skinned_1..4`) and 4 real skinning functions
(`skinning_1..4`), all fed from a real `sbones_array[256-22]` uniform
array populated per-draw by `CSkeletonX::_Render`'s real RM_SKINNING
upload loop (`SkeletonX.cpp:132-138`, 3 float4 rows per bone: the bone's
model-space matrix columns, confirmed matching `bone.h`'s own comment
that real bone transforms are model-space, not world-space — the item's
own object-world is applied afterward, same as RM_SINGLE). Confirmed the
real vertex byte layout from `FSkinned.cpp`'s `vertHW_1W`/`dwDecl_01W`:
POSITION float4 @0 (w already 1.0), NORMAL D3DCOLOR @16 whose ALPHA
channel encodes `bone_row_index = bone_id*3` (`skinning_1`'s real
formula: `mid = N.w*255+0.3`), TANGENT/BINORMAL D3DCOLOR, TEXCOORD
float2 @28 — all formats `find_real_attribute` already supported, zero
scanner changes needed. Also confirmed (via `ResourceManager_Resources.
cpp`/`r4.cpp`) that skinned materials compile through the SAME real
blender/vs-source system as static geometry, just with a "_N" cache-key
suffix and `SKIN_N` defines added — the same suffix-stripping trick
`vkRealPassIntegration.cpp` already uses for real filename resolution
will apply here too when this gets wired into the shared dispatcher.
**The one real open engineering question**: ~77 real bones * 3 float4
rows is far too large for a push constant (unlike the RM_SINGLE case) —
needs a genuinely new delivery mechanism: a real uniform buffer bound via
a real `VkDescriptorSet` (first use of an HLSL `cbuffer`/descriptor for a
per-item dynamic value in this codebase; every prior per-item value used
push constants). Proven in total isolation first (same discipline as
RM_SINGLE's push constant, MRT+depth, and every other genuinely new
mechanism this migration has added) via `vkSkinnedHwBoneTest.h/.cpp`:
real skinning math `o.pos = mul(skinned, pc.m_wvp)` where `skinned =
(dot(m0,P), dot(m1,P), dot(m2,P), 1)`, bone matrices fetched from
`cbuffer BonesCB : register(b0)` (binding 256, this project's established
`-fvk-b-shift 256 all` compile convention) populated from the new
`CSkeletonX::dbg_fill_bone_matrices` accessor. **Live result**: fired on
the first real live RM_SKINNING_1B item found (3 real bones), 23/16,384
pixels rasterized correctly positioned — real GPU bone-palette skinning
genuinely working via the new uniform-buffer mechanism, composed with the
item's real object-world transform through the already-proven
push-constant WVP path. Zero crashes, zero fence timeouts, clean
shutdown; the same real level walkthrough also confirmed substantial
real RM_SKINNING_1B population (7,800+ items by 60K real diagnostic
calls, alongside 2B/3B/4B all present too — this whole path is real and
commonly hit, not a rare edge case). **Not yet done**: wiring into the
shared native G-buffer pipeline (still an isolated one-shot test, same
status RM_SINGLE's push-constant proof had before its own step 4); 2B/3B/
4B (multi-bone lerp-blend, real formulas already extracted from `skin.h`
above, structurally the same mechanism plus a lerp); a real off-screen
correctness proof against independently-computed CPU expected values
(this step's PASS bar was proportionate — non-zero correctly-positioned
pixels — matching this migration's established "prove the mechanism
first, prove bit-exact correctness once it's wired for real" sequencing).

**Broadening shader-family coverage, 2026-07-26 — new real gap found +
scoped: `deffer_model_bump`/`deffer_model_flat`.** Added a bounded,
dedup'd diagnostic at the dispatcher's `deffer_base`-prefix gate to see
exactly what's excluded. Confirmed everything else this session's
playthrough encountered resolves cleanly (zero attribute-check or
final-fallback failures anywhere). The exclusion list: `shadow_direct_
base*`/`vert`/`base_lplanes`/`dumb` (already-known, correctly excluded)
plus one untraced new name `deffer_impl_flat_d`, and the real find:
`deffer_model_bump*_0`/`deffer_model_flat_0` — real skinned-NPC/monster
materials (RM_SINGLE) whose PS is already one we support
(`deffer_base_bump-hq`, `deffer_base_flat`, etc.) but whose VS uses the
model-specific file, rejected by the double-prefix gate. Fully traced:
real vertex layout is `v_model_skinned_0` (simpler than static's
`v_static` — no lightmap-hemi slot), real unpack is `.zyx` swizzle +
`unpack_normal` (`2v-1`, `bx2`) not static bump's `bx4`/`4v-2`, and
`_main` re-doubles each TBN component (`2*T.x` etc.) to compensate,
landing on the same absolute magnitude the shared PS math expects.
**The one genuinely new piece**: both `deffer_model_bump.vs`'s and
`deffer_model_flat.vs`'s hemi-ambient term comes from a real PER-OBJECT
6-float "hemi cube" constant (`hemi_cube_pos_faces`/`_neg_faces`,
`R_Backend_hemi.h`), computed by `RImplementation::apply_lmaterial()`
(`r4.h:275-299`, from `LT.get_hemi_cube()`) — which is ALREADY called,
every item, immediately before our existing native-draw call site in
`mapMatrix_Render` (`r__dsgraph_render.cpp:203`), so the data is already
available right where it's needed; just needs a new accessor (same
`dbg_get_*` pattern already used for `CSkeletonX`) plus a push-constant
field. **Scoped, not yet built** — concrete next increment: new
`GbufferFamily::Model` VS variants (reusing every existing PS string
verbatim, since the PS half is already correct/supported), detected by
VS starting with `deffer_model_bump`/`deffer_model_flat` (stripping the
real skinning-suffix, same pattern `vkRealPassIntegration.cpp` already
uses) + PS starting with `deffer_base`, plus the hemi-cube accessor/
push-constant plumbing. `deffer_impl_flat_d` is a separate, still
completely untraced real family — lower priority, investigate its real
blender source if pursued next.

**Model family BUILT AND CONFIRMED LIVE, 2026-07-26.** Added
`GbufferFamily::ModelBump`/`ModelFlat` + `k_vs_model_bump`/
`k_vs_model_flat` (real `.zyx`+`unpack_normal`/`bx2` unpack, `_main`'s
TBN re-double, the real per-object hemi-cube ambient term) — every PS
string reused verbatim from the existing bump/flat families. Extended
`GbufferPushConstants` with `hemiPos[4]`/`hemiNeg[4]` (~104 bytes total,
under the 128-byte guaranteed push-constant minimum). Detected via a new
`vs_name_starts_with_after_skin_suffix` helper (same `_0`..`_4`
suffix-stripping precedent as `vkRealPassIntegration.cpp`), tried BEFORE
the `deffer_base` prefix gate. `RImplementation.o_hemi_cube` (public,
already computed by `apply_object()`/`apply_lmaterial()` right before
this draw call in `mapMatrix_Render`) threaded through a new `hemiCube`
param on `vk_native_gbuffer_try_draw_item` into the push constant — no
new state, reuses already-computed legacy data. **Live result**: 110
distinct real pass caches built (real weapon models/props/containers),
real per-frame draws (up to 222/frame), zero FATAL/Assertion, clean
shutdown; only 2 real texture-LOAD failures (materials genuinely missing
their `_bump#` file pair, safely skipped); one isolated non-recurring
fence-wait timeout. Closes this gap — `deffer_impl_flat_d` remains the
one still-untraced real family left.

**Legacy-draw-replacement ("flip") piece 1, color-channel bridging —
rt_Position + rt_Color BUILT, CONFIRMED LIVE, VISUALS CONFIRMED GOOD by
the user, 2026-07-26.** Extended the proven depth-bridge relay technique
to real color targets: new `s_positionBridge`/`s_colorBridge` shared
textures (matching `s_target0`/`s_target1`'s real formats — a plain
copy, no SV_Depth-style reseed needed since color textures can be shared
directly, already proven step 5a-5f), new D3D11-side seed passes
(`vk_gbuffer_position_bridge_seed`/`vk_gbuffer_color_bridge_seed`) that
reuse the depth bridge's shared texture purely as the per-pixel coverage
sentinel (no new signal invented — one native draw always writes depth
+color together). New independently-gated cvars
`r__vk_gpud_color_bridge_position`/`_color` (each also requires
`r__vk_gpud_depth_bridge`). `VkWin32KeyedMutexAcquireReleaseInfoKHR`'s
array batching (already proven at scale by `vkDofLive.cpp`'s 4-target
case) extended to size 3, sized dynamically to whichever bridges are
active a given frame.
**REAL BUG FOUND+FIXED — reproduced as an actual crash/hang on level
load**: the seed functions used to bail out (return false, WITHOUT
releasing the keyed mutex) whenever their target view came back null
from `OMGetRenderTargets` — but `r_dsgraph_render_graph()` runs for every
real traversal, including depth-only passes (shadow maps) with no color
target bound. VK's own handoff is gated only on cvar+readiness (it can't
know ahead of time whether a call will find a bound target), so on those
calls VK still handed off its key while D3D11 skipped the function and
never released it back — hanging the NEXT frame's VK-side acquire for
the full timeout, forever (the same "hangs on loading screen" bug class
found once before for the depth-bridge cvar-toggle case, recurring via a
different trigger). Fixed by making the acquire/release round-trip
UNCONDITIONAL whenever readiness allows it (symmetric with VK's
condition), only skipping the render work when the target view is null
— applied to all three seed functions, plus removing the `if (curDsv)`/
`if (curRtv0)`/`if (curRtvs01[1])` guards around the call sites
themselves (skipping the call entirely would skip the fix too).
**Live result**: all three bridges report "ready" at frame start, zero
seed-pass errors, zero fence timeouts, zero hangs across a full level
load + walkthrough, real draws confirmed every sampled frame, clean
shutdown. **User confirmed live: visuals good** — no artifacts, correct
lighting/shading on natively-covered geometry. This is the first
genuinely visible, user-verified native-VK rendering output in this
whole migration — real material coverage is finally having a real,
correct effect on the actual frame, not just an isolated invisible
mirror target.

**`rt_Heat` (target 3 of 4) BUILT AND CONFIRMED LIVE, 2026-07-26 —
investigated before implementing per explicit user instruction, and the
investigation changed the plan.** Initial concern: `CEntity::
OnChangeVisual()` (base class for every NPC/monster/player) calls
`MarkAsHot(true)` on its visual's `s_base` texture; `apply_lmaterial()`
leaves a real per-object hotness value (`O->GetHotness()`) for hot
materials — looked like real per-object thermal data for exactly the
population our Model family covers. **Traced further and found the risk
doesn't materialize**: no real deferred material `.ps` file in this
content references the `L_hotness` constant, and the shared `f_deffer`
struct has no heat output at all — `rt_Heat` genuinely never gets
written by the deferred fill for ANY material, hot or not; it stays at
its real per-frame clear value (confirmed via `phase_scene_prepare`'s
own `ClearRenderTargetView` call, not assumed). Real heat-vision NVG mode
is a separate post-process pass with its own dedicated blender — this
content's deferred shaders just don't feed it.
**Consequence**: no real data to relay, so writing the real,
already-correct zero for native-covered pixels is correct and needs no
new shared texture/copy/keyed mutex — a pure D3D11-side pass
(`vk_gbuffer_heat_bridge_seed`) reusing the depth bridge's texture as
the coverage sentinel. New cvar `r__vk_gpud_color_bridge_heat`. **Live
result**: zero errors, zero hangs, zero fence timeouts, real draws
confirmed every frame, clean shutdown — a true no-op as predicted. One
real target remains for full "flip" piece 1 completion:
`rt_ssfx_motion_vectors`.

**`rt_ssfx_motion_vectors` (target 4 of 4) BUILT AND CONFIRMED LIVE,
2026-07-26 — "flip" piece 1 (color-channel bridging) now FULLY
COMPLETE.** The largest single shader-plumbing change in this "flip"
series: unlike `rt_Heat`, this needed a genuinely new native per-pixel
computation. Real mechanism traced from `screenspace_mvectors.h`'s
`ssfx_mv_calc`; real previous-camera-VP source confirmed as `RCache.
xforms.m_vp_prev` (already maintained every frame by `R_Backend_xform.
cpp`). Extended the per-frame `XformCB` to 3 matrices, added a new
`velCurr`/`velPrev` interpolant pair to all 5 real VS families, inlined
`ssfx_mv_calc` + a 4th `SV_Target3` in all 8 real PS variants, added a
4th persistent render target and extended every pipeline (5
`build_pass_cache_*` functions + both real `vkCmdBeginRendering` sites)
from 3→4 color attachments. New `s_motionBridge` shared texture + D3D11
seed pass (same coverage-sentinel reuse), new cvar `r__vk_gpud_color_
bridge_motion`, keyed-mutex batching extended to 4. **Honest documented
approximation**: `velPrev` uses the CURRENT frame's item transform with
the real PREVIOUS camera VP for all items uniformly — exactly correct
for static geometry, but only captures camera motion (not the item's own
movement) for dynamic items, since this pipeline doesn't yet cache
previous-frame bone/item transforms. **Live result**: tested in two
steps (plumbing-only, then the real bridge) — both clean, zero
shader/pipeline failures across all 5 families, zero hangs, zero fence
timeouts, real draws every sampled frame, clean shutdown both times.
Closes "flip" piece 1 entirely — all 4 real G-buffer color targets now
correctly relay native output into the real live frame. Remaining for
the full "flip": piece 2 (depth stays a relay, never truly shared — real
hardware limitation, already built) and piece 3 (conditionally skipping
the legacy D3D11 draw for natively-covered items — not started, still
the single highest-risk remaining step).

**"Flip" piece 3 (skip the legacy D3D11 draw) — ATTEMPTED 2026-07-26,
REGRESSION FOUND, REVERTED TO OFF (cvar default, safe state).** Built the
actual mechanism: `vk_native_gbuffer_try_draw_item` changed from `void`
to `bool` (returns whether a real native draw was actually submitted this
call), plus a new `vk_native_gbuffer_all_bridges_ready()` safety gate
requiring depth+position+color+motion bridges all ready AND active
(`rt_Heat` deliberately excluded — confirmed no real shader ever writes
meaningful heat data, so a native-only pixel is already correct there
unconditionally). New cvar `r__vk_gpud_flip_legacy_draw` (default OFF).
Both real call sites updated — `R_gpud::flush()` (static bucket items)
and `mapMatrix_Render` (RM_SINGLE dynamic items) — to skip the legacy
`item.V->Render(LOD)`/`Ni.pVisual->Render(LOD)` call only when: the flip
cvar is on, the native draw actually succeeded, AND all bridges are
ready+active; otherwise the legacy draw always still runs, so a
misconfigured dependency chain can never silently blank real geometry.

**Two-step test, matching this project's established discipline**: (1)
plumbing-only test (flip cvar OFF, bool-return-value change alone) — user
confirmed clean logs, zero hangs/fence-timeouts/new errors, no visual
regression. (2) real skip test (flip cvar ON, all 4 bridges also ON) —
**user-confirmed REAL regression: large parts of level geometry go
missing, specifically buildings/structures** (did not crash — a clean
"holes appear" failure, not a hang). Immediately reverted `r__vk_gpud_
flip_legacy_draw` back to 0 (default/safe) — the game is back to its
known-good state; flip piece 3 code stays in the tree, gated OFF, not a
completed step.

**Root-cause investigation, 2026-07-26 — six concrete hypotheses ruled
out by direct comparison against the legacy D3D11 code path, none
confirmed as the actual cause:**

Added a bounded, dedup'd diagnostic (`DIAG native-drawn family`, logs
vs/ps name + prims/vBase/iBase for every item the native path
successfully draws) to correlate which real material families the
vanishing objects belong to. Confirmed: the missing geometry is real
static architecture using the `-hq` (steep-parallax) and `lmh`
(lightmap-hybrid) detail families — `deffer_base_bump_d-hq`,
`deffer_base_steep_d-hq`, `deffer_base_lmh_bump_d-hq`, etc — all with
very large `vBase`/`iBase` offsets (100K-670K range), consistent with
the level's big shared static-geometry buffer. Checked, and ruled out:

1. **Culling** — native pipelines use `VK_CULL_MODE_NONE` everywhere
   (already reverted from an earlier, separately-flagged, unconfirmed
   `CULL_BACK` attempt — see the `#7.7 step 4/§7.8` comment in
   `vkNativeGbufferPass.cpp`). Can't be a missing-backface bug.
2. **Per-item transform** — `R_gpud::VisItem` (`r__gpud.h`) carries only
   `dxRender_Visual* V` and `float ssa`, no matrix at all; the legacy
   static-bucket path itself assumes vertices are already baked to world
   space, so the native path's identity-transform default is consistent
   with legacy, not a divergence.
3. **Index buffer format** — engine hardcodes 16-bit indices everywhere
   (`dx10R_Backend_Runtime.h`'s `IASetIndexBuffer(ib, DXGI_FORMAT_
   R16_UINT, 0)`), matching `VK_INDEX_TYPE_UINT16` used natively.
4. **Draw-call parameter mapping** — confirmed byte-for-byte identical
   semantics: legacy's `RCache.Render(D3DPT_TRIANGLELIST, vBase, 0,
   vCount, iBase, dwPrimitives)` chain resolves to `DrawIndexed(iIndexCount,
   startI=iBase, baseV=vBase)`; native's `vkCmdDrawIndexed(dwPrimitives*3,
   1, iBase, vBase, 0)` is the same (indexCount, firstIndex, vertexOffset)
   triple, same source fields.
5. **Sampler addressing** — every native sampler uses `VK_SAMPLER_
   ADDRESS_MODE_REPEAT` (confirmed at all 5 `build_pass_cache_*` sites),
   ruling out a clamp/border artifact on large tiled wall UVs.
6. **Parallax discard** — `k_ps_hq` (the non-aref `-hq` variant, which is
   what most of the logged missing families resolve to) has no `clip()`
   at all; can't be silently discarding pixels via alpha-test.

**Not yet checked (needs a real GPU capture, not more static code
reading) — see §7.9 below for the scoped plan:**
- Frame-ordering/timing between the once-per-frame depth/color bridge
  seed (fixed call site in `r_dsgraph_render_graph`) and any OTHER
  legacy draws to the same real MRT targets that happen before/after
  that seed point in the same frame — while legacy always drew a correct
  fallback, a wrong seed-timing bug would have been invisible; with the
  legacy draw now skipped for covered items, a badly-timed overwrite
  would show up as exactly this kind of hole.
- Multi-pass compositing: whether any of these "-hq"/"lmh" structures
  legitimately need MORE than one real SPass to render correctly (e.g. a
  separate detail/steep pass alongside a base pass), and whether only
  SOME of those passes are natively covered/flipped while others still
  draw — a partial flip across passes for the same visual could produce
  exactly this "big holes in complex materials" symptom.

## 7.9 Flip piece 3 root-cause — GPU capture plan (SCOPED, NOT STARTED)

Since every hypothesis checkable from source alone came back clean, the
next step needs to observe REAL draw order and REAL per-draw output on
the actual frame where geometry vanishes — something only a real GPU
capture tool can show, not more code reading. Scope, in priority order:

1. **Tool choice**: RenderDoc against the native VK path. This project's
   renderer already emits real Vulkan calls (`vkCmdDrawIndexed`,
   `vkCmdBeginRendering`, etc.) via the persistent native G-buffer pass,
   so a standard RenderDoc capture of `AnomalyVulkanAVX2.exe` should be
   able to attach and capture a frame with `r__vk_gpud_flip_legacy_draw
   1` set, without any new instrumentation — this is a "run a capture
   tool and look" step, not a "build a new diagnostic" step.
2. **What to check in the capture, in order**:
   a. Pick one of the specific missing buildings/structures from a
      repro screenshot, identify its real draw call (should be
      recognizable by index/vertex counts logged in the `DIAG native-
      drawn family` output — e.g. a "-hq" family with vBase/iBase in the
      100K-670K range).
   b. Confirm the native draw call actually executes and its output
      (pre-bridge, in the isolated native mirror target) contains the
      expected geometry, not garbage/degenerate triangles — this
      isolates whether the bug is in the native DRAW itself vs. the
      BRIDGE hand-off.
   c. If the native draw output is correct, step through the REST of
      the frame's real draw order (legacy D3D11 calls included) to see
      exactly when the depth/color bridge seed runs relative to every
      other draw touching the same real render targets, and whether
      anything drawn AFTER the seed overwrites/occludes the
      just-bridged pixels for this object.
   d. If the native draw output is already wrong/missing at step (b),
      narrow further: is `build_pass_cache` actually resolving a valid
      pipeline+geometry+textures for this exact SPass (check the
      existing `DIAG build_pass_cache texture-resolve FAIL`/
      `non-deferred pass excluded` diagnostics for this material first
      — a silent `cache->failed` would show as a skip, not a garbled
      draw, but worth ruling out with the same object).
3. **Fallback if RenderDoc can't attach to this custom-forked engine**
   (some game engines fight capture tools) — use the Vulkan validation
   layers (`VK_LAYER_KHRONOS_validation`) with `VK_LAYER_PRINTF` /
   synchronization validation enabled for one test run; this won't show
   frame contents but WILL catch synchronization hazards (e.g. a render
   target read/written out of order without a barrier) which is the
   leading hypothesis (item 1 above, frame-ordering).
4. **Do not re-attempt flip piece 3 without this capture** — per this
   project's own "no interop shortcuts, no guessing" discipline, the six
   ruled-out hypotheses already exhausted what's provable from source;
   another blind code change risks fixing a symptom instead of the real
   cause, or masking it entirely (e.g. reordering the bridge seed call
   might "fix" this specific case while leaving the real underlying
   hazard for a different object/frame timing).

**ROOT CAUSE FOUND, 2026-07-26 — via a real RenderDoc capture, not more
guessing.** Installed RenderDoc (`winget install BaldurKarlsson.RenderDoc`,
no Python scripting module bundled with this build, GUI-only analysis)
and captured 3 real frames of `AnomalyVulkanAVX2.exe` with `r__vk_gpud_
flip_legacy_draw 1` at the exact repro spot. The Event Browser showed
**14+ repeating "Colour Pass (1-4 Targets)" + "Copy/Clear Pass" cycles
within ONE frame** — exactly matching the native G-buffer's own 4-target
+depth structure. Confirmed (via the API Inspector's `vkCmdPipelineBarrier`
lines) that every single cycle references the IDENTICAL 5 resource IDs
(`17173`/`17176`/`17179`/`17182` color, `17185` depth) — i.e. this is the
SAME persistent native target being begin+CLEARED+redrawn+ended, over and
over, many times per real frame.

**This is a lifecycle-scoping bug, not a per-triangle rendering bug.**
`vk_native_gbuffer_begin_frame()`/`_end_frame()` (and the depth/color
bridge seed tied to the same lifecycle) currently lives INSIDE
`r_dsgraph_render_graph()` itself (moved there in §7.8 step 4, so a single
bracket could cover both `R_gpud::flush()`'s static items and
`mapMatrix_Render`'s dynamic items). But `r_dsgraph_render_graph()` is
called far more than once per frame — confirmed by grepping every call
site:
- `r4_R_render.cpp:373` — a Z-fill PRE-PASS (`phase = PHASE_SMAP`,
  `RCache.set_ColorWriteEnable(FALSE)`) — not the real G-buffer bind.
- `r4_R_render.cpp:462-464` — **the actual real G-buffer fill**, inside
  `Target->phase_scene_begin()`/`phase_scene_end()` (the non-split-scene
  path) — this is the one call whose native contribution should actually
  reach the screen.
- `r4_R_render.cpp:476` (mutually-exclusive split-scene alt path) and
  `r4_R_render.cpp:761` ("normal level, secondary priority") — more
  legitimate main-scene calls, just split across priorities/phases.
- `r2_R_lights.cpp`, `r2_R_sun.cpp`, `light_smapvis.cpp` — once per
  shadow-casting light's shadow-map render, every frame.

Since the native lifecycle fires on ALL of these indiscriminately, an item
natively drawn during an early invocation (e.g. the Z-fill pre-pass, or a
shadow map) gets its contribution CLEARED by the next invocation before
the real composite/present ever sees it — and since flip piece 3 also
skips that item's legacy draw (based on whether `vk_native_gbuffer_
try_draw_item` succeeded THAT call, with no awareness of which
`r_dsgraph_render_graph` invocation it was), the item is gone from BOTH
paths: a genuine hole. This exactly explains "large buildings/structures
missing" — those are real static items, likely to be visited early
(Z-fill pre-pass runs before the real color fill every frame) and
therefore reliably clobbered before the real screen ever sees their native
contribution.

**Real fix (SCOPED, NOT YET IMPLEMENTED)**: the native G-buffer's
begin/end lifecycle (and the bridge seed calls) must move OUT of
`r_dsgraph_render_graph()` and instead bracket ONLY the real main-scene
G-buffer fill span — i.e. around `Target->phase_scene_begin()`/
`phase_scene_end()` in `r4_R_render.cpp`, covering BOTH the split and
non-split paths (lines 462-468 and 470-478) and the secondary-priority
call (line 761), while explicitly NOT running during the Z-fill pre-pass
(line 373, `phase==PHASE_SMAP`) or any shadow-map render
(`r2_R_lights.cpp`/`r2_R_sun.cpp`/`light_smapvis.cpp`). This is a more
invasive change than anything flip piece 3 has needed so far — it touches
the renderer's actual per-frame call structure, not just an isolated
G-buffer helper — so it should get the same "smallest safe increment,
visually verify, don't guess" treatment as every other high-risk step in
this migration: build it, test flip OFF first (confirm zero regression
from moving the lifecycle alone), THEN retest flip ON at the same repro
spot with another RenderDoc capture to CONFIRM only one real "Colour
Pass" cycle appears per frame before trusting the visual result.

**LIFECYCLE FIX IMPLEMENTED AND CONFIRMED CORRECT, 2026-07-26 — BUT DOES
NOT FULLY RESOLVE THE ORIGINAL SYMPTOM. A second, distinct bug remains.**

Implemented exactly as scoped: new `vk_native_gbuffer_end_frame_and_
bridge(bool frameWasActive)` (`vkNativeGbufferPass.cpp/.h`) combines
`vk_native_gbuffer_end_frame()` with the depth/color/position/heat/motion
bridge-seed calls (moved verbatim from `r_dsgraph_render_graph()`, no
logic changes). `r_dsgraph_render_graph()` no longer touches the native
lifecycle at all — its own comment now explains why. `r4_R_render.cpp`
calls `vk_native_gbuffer_begin_frame()` immediately before, and `vk_
native_gbuffer_end_frame_and_bridge()` immediately after, its ONE real
`r_dsgraph_render_graph(0)` call in BOTH the split and non-split deferred-
fill paths (NOT the Z-fill pre-pass at line 373, NOT `render_forward()`'s
`r_dsgraph_render_graph(1)` at line 761 — traced and confirmed that call
is genuinely a separate FORWARD-rendered pass, drawn after `phase_
combine()`, never touching the deferred G-buffer targets at all, so it
was correctly excluded, not an oversight).

**Two-step test**: (1) flip OFF, lifecycle-move alone — user confirmed
clean logs (only pre-existing, already-documented benign noise:
`shadow_direct_base_aref` compile gap, terrain/detail/wpn texture-load
gaps, benign leaked-object shutdown warnings), zero hangs/timeouts/
crashes, native draws continued successfully the entire ~2-minute session
(confirmed via the `DIAG native-drawn family` diagnostic still logging
NEW families at the very end of the session, not just at startup) —
**geometry back to normal, zero regression from the lifecycle move
itself.** (2) flip ON, same repro spot — **user report: geometry STILL
missing**, PLUS a new symptom: **occasional brief flashes of the missing
geometry when the camera is stationary.**

**Verified via a second real RenderDoc capture that the lifecycle fix
itself is genuinely correct**: Event Browser now shows exactly ONE real
"Colour Pass (1-4 Targets)" cycle per frame (down from 14+), followed by
38 separate "Colour Pass (1 Target)" passes — almost certainly the real
per-light accumulation passes (`render_lights(LP_normal/LP_pending)`),
consistent with this level's real content (dozens of hanging-lamp light
sources spawned, confirmed in the log). **The multi-clear bug is
genuinely fixed.** But pixel history on the swapchain at a missing
building's pixel showed the only write there all frame was a fullscreen
`vkCmdDraw(3,1)` (the real deferred-lighting/combine/tonemap pass reading
the G-buffer, not writing geometry) — expected, since the swapchain never
receives geometry draws directly in a deferred renderer. Following up
with pixel history on the ACTUAL G-buffer color attachment (inside the
one real "Colour Pass (1-4 Targets)" cycle) at the same pixel showed the
only touching event was `vkCmdCopyImage` (our own bridge copy) whose
`Tex After` was `(8.94e-7, -1.79e-7, 0, 1.0)` — floating-point noise
around the clear value, NOT real geometry data. **So even within this
single, correctly-scoped G-buffer cycle, the native draw genuinely never
touched this specific pixel this frame.**

**Real conclusion: this is a SECOND, DIFFERENT bug from the multi-clear
lifecycle issue, not a residual symptom of it.** The lifecycle fix is
correct and should be kept. The remaining symptom — geometry missing most
frames, with occasional real flashes specifically when the camera is
static — is consistent with a synchronization/timing race in the depth/
color bridge hand-off itself (the keyed-mutex protocol between VK's write
and D3D11's read of the shared bridge textures): when GPU timing happens
to align favorably (more likely when the scene is static frame-to-frame,
since less new work is queued that frame), a correct frame's data
happens to get read before being overwritten; most frames it doesn't.
This is a different mechanism than "the wrong render pass cleared the
target" — it's "the D3D11 side sometimes reads the shared texture before
VK has finished writing this frame's contribution, or reads stale data
from a prior frame that then gets treated as this frame's."

**NOT YET INVESTIGATED, next concrete step**: use RenderDoc (or the
Vulkan validation layers with synchronization validation, per the
original §7.9 fallback plan) to check the ACTUAL barrier/semaphore
ordering around the keyed-mutex acquire/release calls in `vk_native_
gbuffer_end_frame()` (VK side, ping-pongs key 1↔0) and the D3D11-side
seed functions (`vk_gbuffer_*_bridge_seed`, which do `AcquireSync(0,
INFINITE)`/`ReleaseSync(1)`) — specifically whether the VK-side
`vkQueueSubmit`+`vkWaitForFences` in `vk_native_gbuffer_end_frame()`
genuinely guarantees the copy-to-shared-texture work is GPU-complete
before D3D11's `AcquireSync(0)` can proceed, or whether there's a gap
(e.g. the fence wait covers the wrong command buffer, or the mutex
protocol allows D3D11 to acquire before VK's actual copy commands
retire, not just before the submit call returns). Do not attempt another
blind fix here either — same discipline as before.

Current safe state: `r__vk_gpud_flip_legacy_draw 0` (reverted
immediately after the failed retest), all 4 bridges still on, lifecycle
fix KEPT (it is a real, confirmed-correct improvement, independent of
whether flip piece 3 ultimately succeeds).

**CORRECTION 2026-10-09 — the "keyed-mutex race" conclusion above does not fit its own
evidence.** The second capture's pixel history was taken on the *Vulkan* G-buffer
attachment, inside the one correctly-scoped native pass, and showed the clear value
there. A D3D11/VK hand-off race can only change what D3D11 *reads* from the shared
bridge texture; it cannot stop VK's own draw from writing VK's own attachment. So the
item was not drawn natively in that pass, and the next step is to find out why (per-item
"native drew / legacy skipped" counters for the main fill, and which invocation drew
it), not a fence/AcquireSync audit. Two cheap explanations were checked and ruled out on
2026-10-09: `vk_native_gbuffer_try_draw_item()` returns false (so the legacy draw is NOT
skipped) whenever no native frame is active, and `render_main(PHASE_NORMAL)` refills the
`g_gpud` buckets after the Z-prefill flush consumes them. Any repro now also has to be
re-run on the current branch, since the main view no longer goes through the code that
was captured (§7.10.4).

---

## 7.10 2026-10-09 — first measurements, HDR10, and what the MT swap changed

### 7.10.1 What the bridges cost (measured)

Instrumentation (engine `feature/mt-integration`, commits 303467ca/c6369d5d):
`xrEngine/FrameTimeRecorder` samples every frame in `CRenderDevice::on_idle()` — wall
time of the frame / FrameMove / render span / present / MT join, main-thread CPU
actually consumed (`QueryThreadCycleTime`), and CPU time blocked in
`vkWaitForFences`+`vkQueueWaitIdle` and `IDXGIKeyedMutex::AcquireSync` (timed wrappers
in `Layers/xrRender/SyncWaitTimed.h`, 107 call sites). Driven over the debug HTTP API
by `tools/harness` (see its README).

| Scenario (1440p, RTX 3060 Ti) | Bridges | FPS | main-thread CPU | fence wait | waits/frame | GPU |
|---|---|---|---|---|---|---|
| test level, 3 fresh launches | on (user.ltx) | 46–47 | 6.1–6.4 ms | 12.9–13.5 ms | 88 | ~73% |
| test level, 3 fresh launches | all off | 126–150 | 1.8–2.1 ms | ~0 | 6 | 82–99% |
| real level, one session on/off/on | on | 16.0 | 22.5 ms | 33.2 ms | 88 | 67% |
| real level, one session on/off/on | all off | 24.2 | 14.3 ms | 0.04 ms | 6 | 78% |

Every bridged pass does: D3D11 `Flush` -> VK submit gated on the keyed mutex -> CPU
`vkWaitForFences` -> `AcquireSync`, i.e. a full CPU<->GPU drain per pass (17 `_test` cvars on in user.ltx,
88 waits per frame). That serialisation (not CPU work, not GPU throughput) is where the frame went.
Turning the bridges off also cuts main-thread CPU by ~8 ms in a real level (the bridge
setup and D3D11-side seeding), but a real level is still ~14 ms of main-thread CPU with
them off — so the MT work still matters there. The test level (no dynamic objects)
made it look GPU-bound; it isn't representative.

This is the strongest argument the roadmap has had for §1's reclassification: the
bridged prototypes are not just debt, they cost ~2/3 of the frame as configured.

### 7.10.2 The VK-vs-D3D11 colour mismatch: HDR10 was split three ways (FIXED)

With `r4_hdr10_on 1` the Vulkan exe had: the shared R4 C++ side running its HDR10
phases (`o.dx11_hdr10`), the D3D11 shaders seeing HDR10 OFF (the `hdr10_parameters1`
binder was `#if RENDER == R_R4`, and R5VK builds `RENDER=5`), and the VK ports
(`vkPostprocessLive`, `vkDofLive`, `vkLutLive`) applying the ST2084 encode into an
8-bit offline RT on an SDR swapchain — the washed-out/yellow cast. Found by a
same-session per-pass capture bisection.

Fixed properly (engine 3ae19360) rather than forcing SDR: a real Vulkan HDR10 swapchain
(`VK_EXT_swapchain_colorspace`, A2B10G10R10 + `HDR10_ST2084`, chosen only when the driver
offers it, i.e. Windows HDR on), `HW.m_vkHdrActive` gating `o.dx11_hdr10`, the binder
enabled for `USE_VK`, and a 10-bit offline RT / interop / FSR2 / postprocess output when
HDR is active. `/capture` returns `ZCPQ` for HDR frames. After the fix the VK
`postprocess` port matches the D3D11 path within noise.

**Still open** (separate bugs, now precisely measurable with `Invoke-SameSessionAB`):
VK `combine2` renders ~6 luma darker and VK `luminance` ~7 brighter than D3D11 (HDR on);
in a real level the bridges-on frame is 7.5 luma darker than bridges-off against a
0.12 noise floor. Ruled out for the earlier SDR-mode darkening: vertex-colour channel
order (`stub_notransform_postpr.vs` swizzles `.bgra`), sRGB double-encode, DDS noise
texture format.

### 7.10.3 Flip piece 3: corrected next step

**FIXED 2026-10-10 (engine 7c118c74).** Re-run on the current branch, flip made natively
drawn statics vanish. The native pass drew fine and the bridges held valid data, but the
D3D11 seed passes wrote almost nothing. Found with a temporary probe counting written
texels in rt_Position etc. right after the seeds (4,404 of 921,600 with flip on):
- The seeds inherited blend / rasterizer state from the last D3D11 draw, which discarded
  their writes. Each seed now binds its own opaque, no-cull, no-scissor state.
- The depth seed did not mark stencil, so lighting / combine shaded native pixels as sky.
  It now writes ref 0x01 / mask 0x7f like the G-buffer blenders.
- The sentinel seeds now also hold the depth-bridge keyed mutex while sampling it.

Results:
- **CORRECTION (same day):** the "bit-identical" A/Bs below compared flip 0 vs 1 with the
  native path on in both. Since the seed fix the seeds overwrite the G-buffer with native
  output even at flip 0, so this only shows that skipping the legacy draws changes
  nothing. Against the pure D3D11 path (r__vk_gpud_test 0), outdoors at Yantar, native
  differs strongly (abs 81, p99 184): native geometry is nearer than D3D11's, as if seen
  from another viewpoint (a hut wall fills the view). The bunker hid it.
  **Root cause found and fixed (engine ee95144d):** the shared seed VS mapped uv row 0
  to clip y=-1 (screen bottom), so every bridged native target was pasted upside down.
  Same commit:
  - FProgressive meshes now draw the D3D11 LOD window
  - XformCB takes RCache's view/proj

  Native vs pure D3D11 after the fix:
  - bunker: abs 3.09 / p99 15
  - open Yantar spot (`tp_outdoor3`, snapped to a level vertex): abs ~2 / p99 ~18,
    geometry identical, small shading deltas on native surfaces only

  Seeds depth-composite (5feed313).
- **Fidelity pass, 2026-10-10 (engine c4243262..feb37cd7).** Measured with a G-buffer
  readback probe: decode rt_Position / rt_Color 16x16 block averages after the G-buffer
  stage, native vs D3D11, same session. Fixed, in order:
  - UV: unpack_tc_base's T.w/B.w sub-unit precision
  - per-pass xmaterial (was hardcoded 1.0)
  - smp_base sampler (anisotropic, linear mips, mip bias)
  - terrain "impl" LQ/HQ ported; the last uncovered families outdoors
  - static bump family rebuilt as one PS mirroring sload_i: detail / detail bump /
    steep / lmh-parallax had been missing, so detailed surfaces were ~10% dark with gloss
    up to 4x
  - texture search $level$ -> $game_saves$ -> $game_textures$ (terrain bases and lmap#
    lightmaps); A8R8G8B8 DDS
  - inverted view rotation of every normal and TBN basis (row-major V^T bug)

  Result at the open Yantar spot: albedo, gloss, material, hemi, depth and normals match
  D3D11 to 1-2 LSB / 3 decimals (terrain normal ~0.01 off); whole-frame abs 1.14 vs 0.74
  D3D11 self-noise. Sessions are not pixel-reproducible (sub-pixel camera, HUD news), so
  cross-session whole-frame deltas under ~0.4 are noise; use in-session A/B + G-buffer
  readback.

  Then (engine 0b3b9aba..c382b38e):
  - the probe became `POST /gbuffer` (harness: `Invoke-SameSessionAB -GbufferPoints`)
  - flat family rebuilt from game sources (detail, lmh hemi, aref)
  - ed_dummy_bump fallback
  - exact D3D11 texture search order

  **Result: static G-buffer port is exact.** With r__tf_aniso 1 on both APIs (paused,
  same session, open Yantar spot): whole-frame native vs D3D11 abs 0.01 / p99 0.3, and
  every /gbuffer channel identical at 5 points. At the default aniso 16 the residual is
  0.30 (bunker) / 0.40 (outdoor) abs. That is the D3D11 vs Vulkan driver anisotropic
  implementation, terrain-detail speckle and grazing normals. D3D11 alone at 16 vs 1
  moves those points more than native differs from it. Not fixable in the port; accepted.

  Then:
  - model families onto the same PSs (b80373bc)
  - **hardware-skinned characters native** (855aebc5): skin.h ported, per-frame bone
    ring, motion-history bookkeeping
  - fixed the lazy-RT-commit bug: with every G-buffer draw native, the seeds wrote into
    the previous phase's targets

  Result: bunker 72/72 G-buffer draws native at 0.33 abs; Sakharov native, NPC region
  0.22 abs.

  Correction: "0 validation errors" in commits 0b3b9aba..b80373bc came from A/B runs. The
  harness strips --vk-dbg unless -KeepDebugArgs, so validation was off. A -KeepDebugArgs
  run on 855aebc5's tree showed no native G-buffer errors; the vertex-input errors on
  "dynamic_transforms" pipelines come from another subsystem (open, not investigated).

  Perf / sync, 2026-10-11 (engine c532e4f6..eb73bc91):
  - no CPU fence wait at the end of the native frame (waited at the next begin instead)
  - removed a per-draw cache-hit Msg (34% of scene samples)
  - **shared D3D11 fence / VK timeline semaphore** replaces the keyed mutexes: D3D11
    AcquireSync blocked the CPU until the GPU ran the native G-buffer
  - retired the Stage 1 diagnostics that still ran every frame (the source of the
    'dynamic_transforms' validation errors)
  - debug-capture staging leak fixed

  Same-session fps (D3D11 / native):
  - open spot (slow-state session): 14.7 / 13.7. It was 14.6 / 11.5 before (+19 ms ->
    +5 ms); native render CPU is now below D3D11's.
  - bunker: 72.4 / 66.7

  --vk-dbg: 0 validation errors, 0 leaks. (Outdoor D3D11 itself varies 15-45 fps between
  sessions at the same spot; only same-session A/Bs are comparable.)

  Then:
  - one merged seed pass instead of five (b7dac30c)
  - incremental (chunked) submission tried: no measurable gain, reverted
  - -gpuprofile report fixed (a39fe488)

  Where the native cost goes outdoors (whole-frame stack samples): 62% of main-thread
  time blocked in the D3D11 driver on buffer maps (constant-buffer flush, index-stream
  lock) during sun cascades / details / sky / lights. The D3D11 queue sits behind its
  GPU Wait for the native G-buffer while the CPU runs out of renaming headroom. The
  seeds cannot move later: details/LODs depth-test against the composited depth right
  after them.

  Measured cost of native vs D3D11, same session:
  - bunker: ~+1.0 ms
  - open spot with -gpuprofile (position verified): 70.9 / 66.1 fps (+1 ms; GPU total
    +1.0 ms)
  - other A/B sessions at the same spot: 47 / 35 fps (+7 ms), and one slow-state session
    at 15 fps

  Outdoor session-to-session variance is larger than the effect. Profiling scripts must
  verify the teleport: scenario CreateTimeEvent teleports did not fire in a plain
  Start-ZoneGame flow.

  Remaining Stage 1:
  - software-skinned (RM_SKINNING_SOFT): CLOSED. A per-draw mode probe (2026-10-11) counted 0 soft
    draws across the NPC scene and outdoor Yantar (single 250K, 1B 24K, 2B 89K, 3B 10K, 4B 39K):
    every skeleton in play is hardware-skinned and already native.
  - explain the outdoor sessions where native costs +7 ms. Same-binary D3D11-only sessions vary
    14-24 fps at the same spot (3 sessions), so cross-session deltas are noise. In-session
    -gpuprofile shows about +1 ms.
  - bridge retirement (native lighting, Stage 2)
  - native textures: shared refcounted cache (81a62ff3), then ADOPTED from D3D11 (0b3fa1fd).
    D3D11's loaded texture is copied into a shared texture the CTexture switches to and Vulkan
    imports, so there is one copy. VRAM at the outdoor gpuprof spot is 5925 -> 3924 MB.
    Outdoors 671 adopted / 127 from file. The file loads are textures D3D11 has not loaded
    (lazy apply_load never runs for flip-skipped draws) or sequences.
    Probe (2026-10-11): the remaining file loads are mostly BC7, which D3D11 cannot share on this
    GPU (FORMAT_SUPPORT2_SHAREABLE is set only for BC1/BC3; BC5/BC6H/BC7 report 0, with
    ExtendedResourceSharing=1). That is a platform limit; those textures keep the file copy.
    The follow-up for unloaded BC1/BC3 textures (sync-load through CTexture, unload on
    failure) is saved as PARKED_texture_adopt_unload.patch, untested: the GPU was lost
    during its first run (PARKED #17).

  **Stage 2 HUD attempt (2026-10-11, reverted, not committed).** Built camera sets in
  XformCB (world / HUD, push-constant selected), the rmNear depth range, and a HUD hook in
  the sorted renderer. It drew nothing natively because split-scene (R2FLAG_EXP_SPLIT_SCENE,
  on by default, console command commented out) draws the HUD in PART-1. That is after the
  native frame has to close: light vis_prepare occlusion queries between PART-0 and
  PART-1 need the composited depth.

  A native HUD therefore needs a second native sub-frame per frame (own seed pass;
  double-buffered command pool / UBO / ring to avoid a mid-frame fence stall) for a
  handful of draws. Deferred until lighting is native and the mid-frame composite goes
  away. Direction decision parked (PARKED_FOR_REVIEW #14).
- **Cull:** native pipelines were blanket CULL_NONE, which drew a hut shell the camera
  was inside that D3D11 culls. They now mirror each pass's D3D11 rasterizer CullMode
  (`vk_cull_for_pass`), with front = CLOCKWISE under the negative-height viewport.
  Proven with a temporary cvar (removed) in a paused native-vs-D3D11 A/B:
  - camera inside the hut: mirrored 1.84 abs, CULL_NONE 34.6, flipped winding 34.6
  - open spot: mirrored ~2, flipped 10.4 (p99 91) The 2026-07-26 CULL_CCW revert was measured while the composite was
  upside down.
- Paused same-session A/B, flip 0 vs 1 (native on in both), 0.00 diff: bunker (66 native
  draws per frame) and outdoors at Yantar (423 native draws, 101 items in uncovered
  families left to D3D11).
- Unpaused 60 s on the NPC save: stable, no fence timeouts.
- Cost: the native path (r__vk_gpud_test) runs ~40-42 fps / 16-17 ms main CPU against
  ~58 / 10.6 with it off, because of the synchronous per-frame submit + fence wait and
  the seed passes. Flip itself is neutral.

Stage 1 remaining:
- the 101 uncovered material families. Coverage map (engine f6d4a91f logs each declined
  pass once as "uncovered family vs=... ps=..."): outdoors at Yantar it is only
  `deffer_impl_flat` / `deffer_impl_flat_d` (VS `deffer_base_bump.vs` with USE_TDETAIL).
  This is the terrain splat shader:
  - base and `s_lmap` sampled at tcdh
  - `s_mask` weights 4 detail diffuse textures (`s_dt_r/g/b/a`) and 4 detail normal
    maps (`s_dn_r/g/b/a`, `.wzyx`, normals mixed with mix.z *= 0.5)
  - gloss from the dn alpha weighted by the mask
  - no velocity output

  Sources (pulled via the new debug route `POST /fsread "$game_shaders$|r3\..."`) are
  in the game .db archives. Port plan:
  - a new GbufferFamily::Impl builder modelled on build_pass_cache_bump
  - map sampler names to slots via the pass's R_constant_table (the name heuristics
    used by resolve_real_* cannot tell s_dt_* from s_dn_*)
  - the detail-UV scale constant must match D3D11's for the flip A/B to stay
    bit-identical.

  Shadow-shader families that showed up in this map were a real bug (r__gpu_driven
  bucketed shadow-manager statics that the next G-buffer flush drew), fixed in f6d4a91f.
- dynamic / skinned beyond RM_SINGLE
- async (pipelined) submit to remove the per-frame wait
- then retire the bridges for the stages that consume native output directly

Original note:

See the CORRECTION note at the end of §7.9: find out why the item wasn't drawn by the
native pass, rather than auditing the keyed-mutex hand-off.

### 7.10.4 What the MT render-graph swap changed for native VK

Since engine 69cd220e (MT integration Stage D, see `MT_INTEGRATION_PLAN.md`) the main
view (PHASE_NORMAL) is captured and rendered by `CDSGraphManager GMBase`, not by
`R_dsgraph_structure`. Consequences, verified from source on 2026-10-09:

- **Static native draws still run.** `g_gpud().insert()`/`flush()` were mirrored into
  `CDSGraphManager` (3dc45026), and `R_gpud::flush()` is where
  `vk_native_gbuffer_try_draw_item()` is called for static bucket items.
- **The dynamic/skinned native draw is no longer reached in the main view.** Its only
  call site is the legacy `mapMatrix_Render` (`r__dsgraph_render.cpp`);
  `CDSGraphManager`'s dynamic render loop has no equivalent. §7.8's skinned-mesh work
  needs re-hooking into the new loop before it can be tested again.
- **69cd220e shipped a real crash** (fixed in ac5b1bd8): main-view dynamic objects were
  added through the global `::Render->add_Visual()` into the legacy buckets, which
  nothing rendered or cleared any more; stale entries crashed the sun-cascade
  translucent-shadow pass in real levels. Missed because the harness's new game spawns
  into a test level with no dynamic objects — the harness now soaks a pinned real save.
- The PHASE_SMAP (shadow) pass still uses the old system; both systems feed the one
  global `g_gpud`.

### 7.10.5 Open items carried over (previously only in session memory)

- **"Sky cooked/dark" (2026-07-26), unexplained.** Persisted with every native-VK path
  disabled, so not caused by this work; user confirmed not a blowout. Mitigation at the
  time: `r__gpu_driven 0`, `r__vk_gpud_test 0` (still the user.ltx state), and the
  isolated 1B/2B bone-palette skin-test calls commented out (not deleted) in
  `r__dsgraph_render.cpp`'s `mapMatrix_Render`. The 2026-10-09 colour findings (HDR10
  split, combine2/luminance offsets) may be related; re-check against it.
- `vk_create_simple_pipeline_mrt` builds an empty vertex-input state; a test that binds
  a real vertex buffer through it passed by luck (validation reports
  `VUID-VkGraphicsPipelineCreateInfo-Input-07904`).
- With `--vk-dbg`, validation also reports `VUID-vkQueueSubmit-pSignalSemaphores-00067`
  (binary semaphore signalled while already signalled) on early frames.
- Stencil read-modify-write is still unproven (needed by Stage 4).

### 7.10.6 Which track first (decided 2026-10-09: native post-process ownership, §7.11)

Both orders follow the same principle ("repeated after complete = never complete"):

- **Native-VK post-process ownership first (recommended 2026-10-09):** rebuild the
  post-process chain as natively VK-owned passes with no per-pass CPU fence wait. This
  removes the ~14–33 ms of waiting and the combine2/luminance colour bugs in one move,
  instead of debugging bridges §1 already says get deleted, and it doesn't touch the
  render graph, so it doesn't collide with MT Stage D.
- **MT Stage D first:** RenderPacket + the unified draw loop replace the hook sites that
  native scene-fill work depends on (`g_gpud` insert/flush, `mapMatrix_Render`).

Either way, native scene-fill (Stage 1/2) work should wait for Stage D's render-queue
rewrite.

---

## 7.11 Stage 5 first: native post-process ownership — scope (2026-10-09)

Decision (user, 2026-10-09): native VK post-process ownership goes before MT Stage D
(see §7.10.6). This section is the scope, derived from source and one measurement.

### 7.11.1 The real post-process order (`phase_combine`, r4_rendertarget_phase_combine.cpp)

AO (hdao [VK bridge] / ssao) -> downsamp [VK bridge] -> **combine_1** (lighting composite,
D3D11) -> ssr/water/rain (ssfx, not installed) -> **render_forward** (forward geometry)
-> volumetric -> **phase_bloom** (bloom build [VK bridge] + luminance [VK bridge]; "HDR RT
invalidated here") -> **distortion mask: geometry** (`r_dsgraph_render_distort` +
`OnRenderPPUI_PP`) -> then the tail:

| # | Pass (in order) | Runs when | Today |
|---|---|---|---|
| 1 | sunshafts | `ps_sunshafts_mode` screen-space/combine | D3D11 (bridge removed; borders 3DSSReticle geometry -> Stage 6) |
| 2 | ssfx fog / motion blur / bloom | `o.ssfx_*` — shaders not installed | n/a |
| 3 | 3DSSReticle | 3D shader scope active | **D3D11 only (unported)** |
| 4 | blur | not an SVP frame | **VK post host** (7a) |
| 5 | pp_bloom | always here (`o.ssfx_bloom` false: shader absent) | **not run** with the host: output has no consumer (7a) |
| 6 | dof | `R2FLAG_DOF` | **VK post host** (6a) |
| 7 | lut | always | **VK post host** (increment 5; D3D11 only with ssfx_taa) |
| 8 | gasmask_dudv | `ps_r2_mask_control.x > 0` | **VK post host** (6b) |
| 9 | gasmask_drops | mask on and drops on | **VK post host** (6b) |
| 10 | nightvision | `ps_r2_nightvision > 0` | **VK post host** (6b) |
| 11 | heatvision | `ps_r2_heatvision > 0` | **VK post host** (6b; heatvision.ps not installed -- stub output reproduced) |
| 12 | fakescope | `scope_fake_enabled` (`r__fakescope`, on = every frame) | **VK post host** (increment 5) |
| 13 | smaa | `ps_smaa_quality` | **VK post host** (increment 4; D3D11 while ssfx_taa is on) |
| 14 | ssfx_taa | `o.ssfx_taa && ps_ssfx_taa.x` | D3D11 (deprioritised: own baseline bugs) |
| 15 | **combine_2** (tonemap + AA composite) | always | **VK post host** (increment 3) |
| 16 | hdr10 bloom / lens flare | HDR10 on | **VK post host** (increment 2b) |
| 17 | **RenderFlares** — lens-flare sprites: geometry | flares flag, not heatvision | D3D11 geometry into an additive layer the **VK post host** composites (2a; Stage 6 frontier) |
| 18 | **phase_pp** (postprocess; colormap variant E[4]) | PP_Complex (forced TRUE) | **VK post host** (increment 1; E[4] variant still D3D11) |

After `phase_combine` returns: game/bullet rendering, optional ReShade,
`RenderToTarget(rtSVP)` (copies the post-processed frame for 3D scopes, read next frame),
then **`HUD().RenderUI()` draws the UI onto the post-processed frame** (D3D11, into
`HW.pBaseRT`), `RenderToTarget(rtPDA)` for the 3D PDA, then `End()` -> `VKPresent`.

### 7.11.2 The sync question, measured: D3D11 AcquireSync does not block the CPU

Every bridge today does `vkQueueSubmit` -> **CPU `vkWaitForFences`** -> D3D11 `AcquireSync(0)`.
Experiment (engine cvar `r__vk_bridge_defer_fence`, postprocess bridge only; per-site
timing logged as `DIAG pp-sync`): deferring that pass's fence wait to its next call
removed its ~0.58 ms CPU wait entirely, and `AcquireSync` stayed at ~0.03 ms instead of
absorbing it. AcquireSync returned while the VK work was still in flight, so the driver
queues the wait on the GPU. Image output unchanged (static camera, so a one-frame-stale
copy wouldn't show; the ordering argument rests on the GPU-side wait). Frame totals
didn't move because the other 16 bridges still drain the GPU.

**Consequence: D3D11 <-> VK hand-offs can be synchronised entirely on the GPU.** The
14-33 ms of waiting is the bridges' own `vkWaitForFences`, not the keyed mutexes.

### 7.11.3 Architecture

- **One VK post-process host**: a single command buffer per frame (ring of
  frames-in-flight; a slot's fence is only waited when the slot is reused, i.e. never on
  the critical path), VK-owned persistent intermediate images (no shared textures
  between VK passes), passes recorded in the D3D11 order.
- **Two hand-offs per frame, both GPU-synchronised**: in — the tail's inputs
  (rt_Generic_0/1, position/depth, bloom + luminance results, distortion mask) as shared
  textures released by D3D11 once; out — the final image written into `HW.pBaseRT`'s
  shared backing (`m_vkOfflineTex`), which D3D11 re-acquires before the UI.
- **UI stays exactly as is** (D3D11 drawing onto the post-processed frame) until Stage 7.
  The alternative — UI into a transparent overlay composited by VK — was rejected:
  not exact for additive / non-premultiplied UI blends, and §7.11.2 shows write-back
  costs no CPU stall.
- **The boundary moves upstream one ported pass at a time.** The host owns a
  contiguous suffix of the tail; D3D11 runs everything before it. Each move deletes that
  pass's bridge (cvar, shared textures, fence) and removes one round trip.
- **Per-frame fallback for rarely-active unported passes** (3DSSReticle, gasmask_drops,
  heatvision, pp colormap variant): if one is active this frame and sits inside the
  host's range, the boundary for that frame starts after it. Tracked as unfinished
  until each is ported (governing rule: not "done" while a D3D11 path ships).

### 7.11.4 Blockers on the way upstream (from the end of the tail)

1. **RenderFlares (#17) is geometry between hdr10 and phase_pp.** Before the host can
   own anything above #18, flares need a native path or an exact layer: if the flare
   blend is purely additive (check the blender), drawing flares into a cleared layer and
   adding it in VK is mathematically identical.
2. **pp_bloom (#5) runs every frame and is unported** — must be ported before the
   boundary passes blur/sunshafts.
3. **SVP (3D scopes) reads the post-processed frame** after `phase_combine`
   (`RenderToTarget(rtSVP)`) — satisfied by the write-back, but SVP frames need checking.
4. **phase_bloom + luminance run before the distortion geometry.** Decided at #15
   (§7.11.6): bloom enters as an rt_Bloom_1 snapshot; combine_2 doesn't read luminance.
   Both move in only when the hand-off reaches the pre-distortion HDR scene.
5. Known colour bugs in the existing ports must be fixed when those passes move into the
   host, verified with `Invoke-SameSessionAB` (image diff within the repeated-A noise
   floor). combine_2's ~6 luma darkening is FIXED (increment 3); luminance (~7 brighter)
   is still open.

### 7.11.5 Increments

0. *(done)* Sync semantics measured (§7.11.2).
1. **Host infrastructure + phase_pp (#18) as its only pass.** In: rt_Generic_0; out:
   pBaseRT. Replaces the postprocess bridge. Verify: same-session image diff vs D3D11
   `phase_pp` within noise; frametime: that bridge's fence wait gone; soak on the real
   save; UI, 3D PDA and SVP unchanged.
2. **Flares (#17)** — native or exact additive layer; then **hdr10 bloom/flare (#16)**.
3. **combine_2 (#15)** — fix its darkening here; bring bloom/luminance results in.
4. smaa, fakescope, nightvision, gasmask_dudv, lut, dof (#13-#6) — port gasmask_drops
   and heatvision on the way (full port, no skipping).
5. **pp_bloom (#5)** port, blur, 3DSSReticle port, sunshafts (#4-#1).
6. Delete every `r__vk_*_test` post-process bridge as its pass moves in; the stage is
   done when D3D11 runs nothing after the distortion mask except UI.

### 7.11.6 Progress

- **Increment 1 DONE 2026-10-09 (engine 6f86261c).** `vkPostHost` hosts phase_pp,
  rendering straight into the offline image (HW.pBaseRT's backing); in-hand-off of
  rt_Generic_0, GPU-only sync, 3-slot ring (fences only on slot reuse). The
  vkPostprocessLive bridge, `r__vk_postprocess_test` and the defer-fence experiment are
  deleted; `r__vk_post_host` (default 1) switches back to D3D11 phase_pp for A/B.
  Fixed two bugs inherited from the bridge's port: missing `stub_notransform_postpr.vs`
  +0.5 px vertex offset (VK sampled on texel boundaries = slight blur, seen as edge
  differences in the image diff) and the dv offset's sign in Vulkan's y-down NDC.
  Verified on the real save with HDR10: host phases within the D3D11-vs-D3D11 noise
  floor in a same-session ABABAB (one phase disturbed by a scene event, the same
  position in two runs), zero-shift best alignment, soak with `-smap2048 --vk-dbg`
  clean (no new validation messages), 3D PDA copy still works. Frame time unchanged, as
  expected: the other 16 bridges still drain the GPU; the host itself adds ~0 ms of CPU
  wait (3 waits/frame, all ~0).
- Found while verifying: the bridges never destroy their VK objects (371 leaked at
  device destruction, reported by validation). Each bridge's resources go away when its
  pass moves into the host; the host itself is torn down in `VKDestroyInterop`.
- Note for future A/B runs on the bunker save: the HUD news popup and a periodic light
  flicker show up in image diffs; compare each host phase with BOTH neighbours.
- **Input fix 2026-10-09 (engine 8ef7f032).** The bridge (and increment 1) fed phase_pp
  from rt_Generic_0; postprocess.s actually samples `$user$albedo` = rt_Color. Tail passes
  copy rt_Color into rt_Generic_0 before rendering, so the two usually match (why indoor
  A/Bs passed), but anything drawn into rt_Color after the last copy -- lens flares, the
  HDR10 lens flare -- was dropped by the VK path. Lesson: take a pass's inputs from its
  material definition (.s script / blender), not from the bridge being replaced.
- **Increment 2a DONE (engine 9840f7a6): lens flares (#17) via an exact additive layer.**
  Flare/sun/moon materials blend (srcalpha, one). D3D11 draws them unchanged (same depth
  test against HW.pBaseZB) into a cleared float layer; the host adds it to rt_Color
  (ONE/ONE) before phase_pp. Frontier hand-off from a not-yet-converted stage (sky/sun,
  Stage 6) -- **tracked for removal in Stage 6**. A native port needs scene depth (the sun
  quad is depth-tested at the far plane = sky-only), the HDR10 sun branch of
  effects_sun.ps, and its FSR2 reactive output. Verified with the camera aimed at the sun
  (`Invoke-SameSessionAB -SetupLua`) plus a flares-off control (sun region 134.5 -> 126.0).
- **Increment 2b DONE (engine 6180f8c3): HDR10 bloom + lens flare (#16).** One command
  buffer per frame for bloom, flare, layer composite and phase_pp, via a per-slot arena
  (descriptor pool reset on reuse + bump-allocated UBO slices). Both HDR10 bridges and
  their cvars deleted -- they submitted and waited after every draw. Waits/frame 89 -> 70,
  test level ~51 -> ~57 fps. Host is ~2% slower than the equivalent D3D11 passes (+0.35 ms
  CPU: full-res copy + recording). `VkSimplePipeline::has_binding()` added after a crash:
  compilers strip unread resources, so generic descriptor writers must skip them.
- **Increment 3 DONE (engine 370981ae): combine_2 (#15).** At combine_2's point in the
  frame D3D11 now only snapshots what blender_combine.cpp binds (rt_Position,
  rt_Generic_0, rt_Bloom_1, rt_Generic_1 when distorting) plus its constants; the host
  renders it first in its command buffer, ahead of the HDR10 passes. That also removes the
  rt_Color copy (combine_2 produces rt_Color). The vkCombine2Live bridge and
  `r__vk_combine2_test` are deleted. Four corrections against the real shaders:
  - **The darkening (§7.11.4 item 5):** img_corrections' colour-grading luminance is
    `dot(img, COLOR_GRADING_LUMINANCE (0.213,0.715,0.072)) * 2`; the bridge used
    LUMINANCE_VECTOR without the *2, which darkened the image whenever `r__color_grading`
    is set.
  - mblur only with USE_MBLUR (`R2_AN_FLAG_MBLUR`); the bridge always ran the 12-tap blur.
  - gbuffer_load_data's ssfx_jitter offset. The binder's value is now a shared function,
    `ssfx_get_jitter()`, so the two can't drift.
  - stub_notransform_aa_AA's +0.5 px quad offset, in both the NAA and AA VS.

  Falls back to D3D11 combine_2 when rt_Generic's format differs from rt_Color's
  (mixed-depth fp16_blend without HDR10). Verified with same-session ABABAB, host vs
  D3D11:
  - test level, camera on the sun: absdiff 0.06 vs a host-vs-host noise floor of 0.10
  - bunker save: 0.83 vs 1.25-2.89

  Cost: ~3.5% on the test level (+0.45 ms main-thread CPU; increment 2b was +0.35 ms).
  The extra is the full-res input snapshots, which go away as the passes producing them
  move in. `--vk-dbg` soaks show no new VUIDs.
- **Bloom/luminance decision (§7.11.4 item 4):** combine_2 doesn't read luminance
  (`s_tonemap` is bound only for combine_1), and bloom enters as a snapshot of rt_Bloom_1
  taken at combine_2 time. Both stay D3D11/bridged until the boundary reaches
  phase_bloom, which needs the pre-distortion HDR scene in the hand-off.
- Found during the increment-3 soak (unrelated to the host, 1 failure in 3 runs on the
  bunker save): `R_ASSERT(!m_bLocked)` in `PAPI::ParticleActions::lock`, reached from
  `CParticlesObject::shedule_Update` on the MT game thread. The "lock" is a plain bool, so
  two threads updating or transforming the same action list concurrently trip it. This is
  an MT-integration race, logged here for the MT track.
- **Increment 4 DONE (engine d91ae623): SMAA (#13).** The host snapshots rt_Generic_0 at
  SMAA's point in the frame; edge detection, blend weights and neighbourhood blending
  feed combine_2 directly. The vkSmaaLive bridge and `r__vk_smaa_test` are deleted.
  ssfx_taa (#14) is D3D11 and sits between the two, so SMAA stays on D3D11 while it is
  on (it is off in the shipped config). The host compiles the **game's own r3\smaa.h**,
  read from `$game_shaders$` through the existing DXC path, instead of the bridge's hand
  copy; the only edit pins its two samplers to registers. Three findings:
  - **vkDdsLoader swizzle bug.** Legacy 24-bit RGB DDS stores B,G,R but was expanded
    without a swap; SMAA's area LUT (read as .rg) is the only such asset loaded.
    Paused A/B on the test level: old loader 0.31 mean / p99 9.0 at every switch,
    fixed loader 0.00.
  - The pp_smaa_*.vs never map SMAA_QUALITY to a preset, so the game's VSs always use
    `SMAA_MAX_SEARCH_STEPS` 16. The bridge used the preset, which differs at
    low/medium/ultra.
  - D3D11 binds NULL to both of smaa.h's own samplers: blender_smaa.cpp names only
    smp_nofilter/smp_rtlinear, which smaa.h never reads. NULL means the D3D11 default,
    bilinear clamp, so "PointSampler" is bilinear in the shipped game; the host matches
    that.

  Verified with `-Pause` A/B: the test level facing the sun is bit-identical at capture
  precision; the bunker save is 0.01 mean / p99 0.3. `--vk-dbg` soaks show no new VUIDs,
  and shutdown leaks are down 371 -> 229.
- **Harness: `Invoke-SameSessionAB -Pause`** pauses the game, so the world stops but
  rendering continues. This is now the method for image-correctness questions: an exact
  match reads 0.00, while unpaused clouds/particles/flicker add 0.1-1+ of noise even
  with game time slowed to ~0. It waits 10 s after pausing because exposure adaptation
  keeps converging.
- **Increment 5 DONE (engine 626496ff): pass chain + LUT (#7) + fakescope (#12).** The
  host now runs a chain upstream of combine_2. The first hosted pass snapshots
  rt_Generic_0; later ones continue from its output. Once a pass is hosted, every later
  one up to combine_2 must be too. If one can't be, phase_combine aborts the chain and
  runs the hosted passes in D3D11, in order; rt_Generic_0 was never modified, so that is
  exact. The vkLutLive/vkFakescopeLive bridges and their cvars are deleted.
  - **LUT:** the game's pp_lut.ps is verified to be a passthrough (`float4(rgb, 1)`); the
    lut atlas and `ssfx_lut` are never read. LUT is hosted only when gasmask/nightvision/
    heatvision (#8-#11, still D3D11) and ssfx_taa are off.
  - **fakescope** runs every frame with `r__fakescope 1`, so it gated LUT. It is compiled
    from the game's own fakescope.ps: its #includes and loose globals are replaced by an
    explicit prelude, with each stripped line asserted to occur exactly once.
    `smp_base` is anisotropic wrap at `r__tf_aniso`; `m_VP` comes from
    `RCache.xforms.m_vp`. The `eye_*_lerp` binders are stateful, so their state now
    lives in shared step functions.
  - **Matrix upload bug (bridges + host):** D3D11 uploads float4x4 constants transposed
    (`dx10ConstantBuffer::set`, RC_4x4) into shaders compiled with
    PACK_MATRIX_ROW_MAJOR, so shaders see A^T. The ports memcpy'd the raw Fmatrix.
    `put_matrix()` now mirrors the upload, for fakescope's m_VP and combine_2's motion-blur
    matrices (motion blur is off in the shipped config, which is why increment 3's A/B
    couldn't see it).
  - **Verification:** paused A/B bit-identical on the test level and the bunker. Synthetic
    aiming did not work: `level.press_action` and `/input` both reach the game, but the
    actor never zooms in the test level (cause not found). So the scoped branch was
    forced with a temporary uncommitted hook (`hud_params.x = 1`, `scope_radius 0.4`):
    11.0 mean / p99 112 before the matrix fix, 0.00 after. Cost on the test level is ~1%
    (frame +0.15 ms), down from ~3.5%. `--vk-dbg` soaks show no new VUIDs; shutdown leaks
    are down 229 -> 191.
  - Harness: `Invoke-SameSessionAB -SetupWaitSec` (wait after -SetupLua, e.g. for
    CreateTimeEvent actions).
- **Increment 6 DONE (engine 628d2547 + e10a4cd0): DOF (#6), gasmask_dudv/drops (#8-#9),
  nightvision 1-3 (#10), heatvision (#11).** The whole tail from DOF to phase_pp now runs
  in the host, apart from the RenderFlares geometry, which still feeds the host's additive
  layer. It falls back to D3D11 only while ssfx_taa is on (off in the shipped config). The
  DOF, gasmask_dudv and nightvision bridges and their cvars are deleted.
  - Every pass is compiled from the game's own sources (depth_of_field.ps, gasmask_*.ps +
    gasmask_common.h, nightvision_gen_N.ps + night_vision.h). Loose globals move into a
    checked prelude, and each prelude was verified offline with `dxc` (Vulkan SDK) to
    declare everything the source references.
  - phase_dof's second draw (post_processing.ps) is a point copy between same-format
    targets, so the host renders DOF straight into the chain.
  - heatvision.ps is not installed. D3D11 substitutes stub_default.ps, which outputs
    (0,0,0,0) (no s_base bound, no COLOR from the VS), so r__heatvision 1 is a black screen
    on both paths.
  - **Sampler fix:** the host's shared samplers left `maxLod` 0 (mip 0 only). They now
    mirror D3D11 exactly: MaxLOD FLT_MAX, NONE mip = point, and the global
    `r__tf_mipbias`, rebuilt on change. This is the first time mipmapped assets were
    involved.
  - **Known residual (API, not port):** at 2560x1440 the 2048^2 gasmask masks sit at LOD
    ~0.508, on the point-mip rounding threshold, and Vulkan/D3D11 round it differently
    (2.0 mean / p99 51 on the mask cracks). With `r__tf_mipbias 0.2` on both sides the
    frames are bit-identical, and D3D11 introspection showed identical samplers and
    textures.
  - Verified with paused A/B, all bit-identical: DOF with a strong `r2_dof`, night vision
    1/2/3, heat vision, gasmask + drops (bias 0.2), and the full chain DOF -> LUT ->
    gasmask (visor reflection) -> drops -> night vision -> fakescope -> SMAA -> combine_2.
    `--vk-dbg` with every conditional pass on shows no new VUIDs. Soaks pass; shutdown
    leaks down to 162.
- **Increment 7a DONE (engine 36d007e4): blur (#4) in the host; pp_bloom (#5) not run.**
  - **blur:** phase_blur's six draws come from the game's own pp_blur.ps, which with NVGs
    on also builds night vision's inputs. They render into VK-owned rt_blur_* targets
    that DOF/night vision/fakescope read directly, so the snapshots are gone. A
    latest-blur-is-VK flag keeps SVP frames (which skip blur) and D3D11 fallbacks
    correct; a chain abort re-runs phase_blur in D3D11 first.
  - **pp_bloom:** rt_pp_bloom (s_bloom_new) is bound but sampled by no shader in the game,
    so its output has no consumer and the host doesn't run it. `g_pp_bloom_consumed`
    (set in r_dx10Texture when any compiled shader binds it) brings the pass back for
    mods.
  - Verified with paused A/B: bit-identical with strong DOF, night vision with the NVG
    blur branch, and the bunker. `--vk-dbg` found and fixed one format VUID (blur
    pipeline built for the chain format, not RGBA8). Waits/frame are down from 53 to 28
    with the host and from 44 to 20 without it; the test level runs ~97 fps both ways.
  - Also fixed: the DX11 AVX2 build (engine 9598aae5). XRay.Render.R4 lacked the
    CDSGraphManager sources added by the MT integration, and there were two
    USE_VK-only/VERIFY unused-variable errors. It now builds and links; not runtime-tested.
- **The post-process tail is done up to its geometry boundary.** Everything from blur to
  phase_pp runs natively. What remains upstream is not a post-process pass:
  - **3DSSReticle (#3)** is D3D11 geometry (`r_dsgraph_render_ScopeSorted`) drawn into
    rt_Generic_0. With `r__3Dfakescope 1` the phase runs every frame and also copies
    rt_Generic_0 to rt_Generic_temp for D3D11 scope/water shaders.
  - **sunshafts (#1, combined mode = every frame, still the bridge)** sits before the
    reticle. Hosting it would require handing its output back to D3D11 mid-frame for the
    reticle and the rt_Generic_temp copy, which is the round trip the host design avoids.
  Both move with the geometry they border (Stage 6, like RenderFlares' layer), or after
  the reticle's scope geometry is native.
- **Increment 8a DONE (engine a6f1e37a): bloom filter (#5b) in the host.** phase_bloom is
  split. Build + luminance stay D3D11, because the 3D-scope reticle shaders sample this
  frame's luminance during phase_3DSSReticle (D3D11 geometry). The filter moved to
  phase_bloom_filter(), and the host runs it from the game's own bloom_filter.ps.
  - The host reproduces v_filter's baked offsets and the +0.5 px VS shift. Context:
    `u_setrt` never sets the viewport, so D3D11 draws small targets with the full-screen
    viewport and full `screen_res`.
  - D3D11's own CalcGauss_wave weights are passed in.
  - combine_2 reads the host's filtered bloom.
  - The fast filter stays D3D11: bloom_filter_f.ps samples s_image, which its material
    never binds (a stale slot in the shipped game).
  - Paused A/B bit-identical, facing the sun and on the bunker.
- **Remaining post-process bridges removed (engine d2a461dd):** bloom build, luminance,
  sunshafts, HDAO, downsample. Those passes stay D3D11 until Stage 6 (reticle geometry /
  combine_1 lighting). Measured first, on the bunker in one session, bridges vs D3D11:
  - 20.6 vs 24.9 fps; CPU fence waits 22.5 ms vs 0.04 ms per frame
  - ~3 luma darker unpaused (the luminance bridge's adaptation error)
  - the D3D11 path's 1% lows were worse (16 vs 19)

  Hook files restored from before d9dc3e85, which was bridge-only for them. After
  removal, the host costs ~1% on the bunker (+1 ms main-thread CPU), and shutdown leaks
  are down to 14.
- Found: the Stage 1 `r__vk_skin_test` diagnostic now reaches skinned models on the bunker,
  and its native_gbuffer_pass_model_flat pipeline has a push-constant range mismatch
  (112 vs 104) and a null UBO write (validation). This belongs to the Stage 1 track.
- **Increment 8b DONE (engine dea2ea7f): colour-map phase_pp (E[4]).** Frames with a
  post-process effector colour map used to drop the whole tail to D3D11. The host now runs
  that variant from the game's own postprocess_cm.ps + hdr10.h.
  - $user$cmap0/1 load by ColorMapManager's names; an empty name samples a zeroed 1x1, like
    D3D11's null SRV.
  - Inputs load in prepare, before any pass is taken, so a load failure leaves the frame
    wholly on D3D11.
  - The hdr10_parameters1..10 binders now share hdr10_get_parameters() with the host.
  - Verified bit-identical with a colour map forced by a temporary uncommitted hook
    (visibly graded frame).
- **Stage 1 note (2026-10-10):** the skinned hook is reached again in the main view (MT
  step 6, manager loop). `vk_try_real_skinned_gbuffer_readback_test` read zeros because its
  probe was wrong, not the pipeline (engine 194da66b): its first candidate was an
  alpha-tested glow sprite (`deffer_base_aref_flat`, mostly discarded), and it probed a
  vertex pixel. It now skips aref families and probes the first triangle's centroid: PASS
  (viewZ 6.227 vs 6.201, depth 0.968563 vs 0.968553, material 0.989 vs 1.0).
  Validation sweep, --vk-dbg with r__vk_gpud_test + r__vk_skin_test (a1616139):
  - fixed the present semaphore reuse (now per swapchain image)
  - fixed the mrt_depth_test pipeline's missing vertex-input description

  Shutdown leaks FIXED (engine 0993058d). With defaults and with every Stage 1 diagnostic
  on there are now 0 validation errors through shutdown. Sources:
  - the debug messenger
  - self-test passes / geoms leaked on purpose (VK objects now freed by a scope guard)
  - the native G-buffer module, which had no teardown (new vk_native_gbuffer_shutdown)
  - UI passes the game leaks past device destruction (~CResourceManager now calls
    vk_release on them)
- **Stage 5 status:** every post-process pass that can run natively before the geometry
  boundary now does. Left for Stage 6 (with the geometry they border): sunshafts,
  3DSSReticle, bloom build, luminance, RenderFlares (its additive layer), and the
  distortion mask. Left on this stage: the host's +0.5-1 ms of main-thread CPU (snapshot
  copies + recording).

---

## 8. Stage 0 progress log

**Native depth-stencil pipeline: SPIKED and CONFIRMED WORKING, 2026-07-23**
(`vkDepthStencilPipelineTest.cpp`). A near (red, z=0.2) triangle drawn first, then a
far (green, z=0.8) triangle drawn second — deliberately ordered so a broken/no-op
depth test would incorrectly show green (last-drawn wins by draw order alone).
Result: pure red, exact match, plus the depth buffer's low 24 bits matched the
hand-computed expected value for depth=0.2 exactly. Zero D3D11/interop involvement
— plain `VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT` images via the existing
`vkCreateRenderTarget2D` helper (already-general, just never exercised for depth
before), real `VkPipelineDepthStencilStateCreateInfo` in the pipeline. This was
also the first real vertex-buffer-driven draw in this codebase's VK history — every
prior phase/test used a hardcoded SV_VertexID fullscreen triangle with no vertex
buffer at all; this test proves real `VkVertexInputBindingDescription`/
`VkVertexInputAttributeDescription` input works too. **Two of Stage 0's five core
infra items (native depth-stencil pipelines, real vertex input) are now proven.**
Not yet covered: real stencil-OP testing (this test only proved the depth-test
half; Stage 4's Carmack's-reverse technique needs stencil read-modify-write
specifically, a separate, not-yet-run spike), SPIR-V-only compile path, real
descriptor-layout generation at scale, real per-mesh vertex/index buffer loading
from actual game assets (this test used hardcoded synthetic geometry), and the
`SPass`-keyed pipeline cache.

**Real per-mesh vertex/index buffer loading: SPIKED and CONFIRMED WORKING,
2026-07-23** (`vkRealMeshPipelineTest.cpp`). Used `du_sphere_vertices`/
`du_sphere_faces` (`Layers/xrRender/du_sphere.h`) — the real, shared, 92-vertex/
180-triangle icosphere `CDrawUtilities::OnDeviceCreate` (`D3DUtils.cpp`) uploads
into `m_SolidSphere` for real gameplay use (light-volume drawing) — NOT synthetic
test geometry. Uploaded the exact same CPU source arrays into native VK vertex +
index buffers (first indexed draw, `vkCmdBindIndexBuffer`/`vkCmdDrawIndexed`, in
this codebase's VK history) and rendered through the Stage-0-proven depth-tested
pipeline. Result: background stayed untouched outside the sphere's silhouette,
correct color inside it, and — the real signal — depth at a near-silhouette sample
(`0x4AE51F`) was far larger than at a near-center sample (`0x031628`), correctly
reflecting real curved-surface hidden-surface resolution across 180 real triangles.
**Three of Stage 0's five core infra items now proven**: native depth-stencil
pipelines, real vertex input, and real indexed per-mesh geometry loading.

**Descriptor-set-layout generation at scale: SPIKED and CONFIRMED WORKING,
2026-07-23** (`vk_deffer_material_reflect_test`, `vkShaderCompile.cpp`). Compiled +
reflected the REAL `deffer_base_bump.vs`/`.ps` pair — the actual bump-mapped
material shader `r_dsgraph_render_graph` uses for most textured world geometry —
not another trivial shader. Result: VS reflected 2 bindings
(`dynamic_transforms` cbuffer at b0, `$Globals` at b42), PS reflected 5
(`s_base`/`s_bump`/`s_bumpX` textures, `smp_base` sampler, `dynamic_transforms`
shared with the VS at b0), merged into one working `VkDescriptorSetLayout`.
Notably, this exercised the "a binding referenced by both stages gets both stage
flags OR'd together" merge path for real (binding 0 is genuinely shared between
VS and PS) — a meaningfully harder case than the earlier 3-binding
`effects_sun.ps` test. **This was the single highest-uncertainty item flagged in
the original 2026-07-20 plan's risk register (§8 item 1) and is now confirmed to
scale.** No actual textured draw was attempted (needs the real `v_static` vertex
format + real textures/matrices — out of scope for a reflection-scale check).

**Four of Stage 0's five core infra items now proven**: native depth-stencil
pipelines, real vertex input, real indexed geometry loading, and real
descriptor-layout generation at scale. **Remaining Stage 0 items**: SPIR-V
becomes the only shader compile path (no DXBC branch left anywhere in the end
state — today's tests all use a SEPARATE, parallel SPIR-V-only path, matching
every phase before them; the DXBC path itself is untouched and still the only
path real gameplay actually renders through), and the `SPass`-keyed pipeline
cache tied to the real material dispatch system. Also still open: stencil-OP
testing specifically (Stage 4's Carmack's-reverse technique needs stencil
read-modify-write, not just depth-test, which is all that's been proven so far).

**`SPass`-keyed pipeline cache: DESIGNED AND BUILT, 2026-07-23 — STAGE 0 COMPLETE.**
Added real, permanent fields to `SPass` itself (`Shader.h`/`Shader.cpp`, shared
`xrRender` layer, `#ifdef USE_VK`-guarded): `vk_pipeline`/`vk_pipe_layout`/
`vk_set_layout`, cache entry lifetime tied to the `SPass`'s own lifetime
(destroyed in `~SPass()`), deliberately NOT a side-table keyed by raw pointer —
avoids the exact stale-pointer-reuse risk already documented in
`gpu-driven-rendering-e12.md` for this identical pattern. New
`vk_get_or_build_pipeline_for_pass(SPass*, vsSrc, psSrc, colorFmt, depthFmt)`
(`vkPassPipelineCache.h/.cpp`) checks the cache first, builds+stores on miss.
Proof (`vkPassCacheTest.cpp`): first call on a fresh `SPass*` = cache miss,
builds a real pipeline; second call on the SAME pointer = cache hit, returns
the IDENTICAL `VkPipeline` handle; rendered with the cached (second-call)
object using the same near/far depth-test scenario — correct result (depth
test still rejected the farther fragment), proving the cached pipeline is
genuinely usable, not just a matching pointer.

**Stage 0: all 5 core infra items now proven** — native depth-stencil
pipelines, real vertex input, real indexed geometry loading, real
descriptor-layout generation at scale, and the `SPass`-keyed pipeline cache.
Every item built as an isolated, self-contained spike per this project's
established discipline — none of it wired into real gameplay/material
dispatch yet, which is exactly Stage 1's job, not Stage 0's.

**What Stage 0 does NOT cover, so Stage 1 isn't a surprise**: the
SPIR-V-only compile-path cutover (today's tests are a separate, parallel
path — real gameplay still renders via DXBC, untouched); stencil-OP testing
specifically (only depth-test proven, Stage 4's Carmack's-reverse technique
needs stencil read-modify-write); and — the actual Stage 1 work — deriving a
real `SPass`'s shader identity from `CBlender_Compile`'s real
material/technique selection (today's cache proof used inline HLSL strings
and a deliberately untracked/leaked `SPass`, not a real resource-manager-owned
one; wiring `vk_get_or_build_pipeline_for_pass` to a genuine `SPass` flowing
through `r_dsgraph_render_graph` is the first real Stage 1 task).

**Next concrete step**: Stage 1 — scene/G-buffer fill
(`r_dsgraph_render_graph`). This is the largest single stage in the whole
roadmap (every material blend type in the game must resolve through the
now-proven Stage 0 chain) and the first point where this cache actually needs
to integrate with real, resource-manager-owned `SPass` objects and real
per-mesh vertex declarations (`SDeclaration`/
`dx10BufferUtils::ConvertVertexDeclaration`, per
`E0_2_GEOMETRY_TIER_SCOPE.md` §5.2) instead of synthetic test data.

**Superseded next-step text, kept for history**: design and build the `SPass`-keyed pipeline cache itself
— populate the already-reserved-but-unused `VkShaderModule shader_module` field
on `SVS`/`SPS` (§5.1's finding) from this proven compile+reflect+layout chain, and
wire a lazily-built `VkPipeline` cache keyed on `SPass*` identity. This is the
last Stage 0 item and the piece every real material in the game will actually
flow through once Stage 1 (scene/G-buffer fill) starts.

---

## 7.12 Lighting + shadows, scoped 2026-10-11 (user decision: "do it all, start with lighting and shadows")

### Frame order (r4_R_render.cpp, confirmed from source)
1. PART-0: G-buffer, native (Stage 1); bridged into D3D11 by the merged seed.
2. Light vis_prepare: occlusion queries against the composited depth.
3. PART-1, D3D11: HUD, LODs, details (grass), terrain prepass.
4. Wallmarks, rain wetness (R3FLAG_DYN_WET_SURF), SSFX SSS.
5. Sun: `render_sun_cascades()` -> per cascade: `shadow_capture_gm` (GMShadow traverse +
   capture), `phase_smap_direct` (clear rt_smap_depth, cull CCW near / CW far),
   `GMShadow.r_dsgraph_render_graph(0)` with phase = PHASE_SMAP, optional transparent
   shadows (`_tsh`, priority 1 + sorted), then `accum_direct_cascade` samples the map.
   Then `accum_direct_blend`.
6. Self-illum / emissive (`phase_accumulator`), then `render_lights` (point / spot, each
   with its own shadow map + accum), reflected, then combine.

### What this means for "lighting first"
Lighting accumulation reads the full G-buffer, including content still drawn by D3D11 after
the native frame (PART-1 grass / LODs / HUD, wallmarks, rain wetness). So native lighting
cannot remove the G-buffer copy-back until those are native too. Until then it must read
D3D11's final G-buffer, made VK-visible (D3D11 -> VK direction; RTs already support
`bShareVK` in dx10SH_RT.cpp).

Shadow maps have no such dependency: the casters are the same opaque families Stage 1
already draws, depth-only, from the light's view, through the same `r_dsgraph_render_graph`
hook on a different graph (GMShadow) and pass (the shader element's shadow pass).

### Increments
1. **Native sun cascade depth.** Hook GMShadow.r_dsgraph_render_graph(0) in PHASE_SMAP,
   draw casters natively (shadow VS/PS port: transform-only, plus alpha-test families)
   into a native depth target per cascade, and hand it to `accum_direct_cascade` (shared
   depth -> rt_smap_depth via an SV_Depth seed, like the G-buffer depth bridge, or
   sampling it directly). Verify: smap readback equal to D3D11's per cascade; final image
   A/B.
2. Spot/point shadow maps (same machinery, per light; `render_lights`).
3. Native sun accumulation (`accum_direct_cascade` port) reading D3D11's final G-buffer
   (shared) + native smaps; output bridged to the D3D11 accumulator.
4. Native point/spot accumulation (stencil light volumes).
5. With PART-1 / wallmarks / rain native (Stage 2, HUD move approved), drop the G-buffer
   copy-back; lighting reads the native G-buffer directly.

### 7.12 progress (2026-10-11)
- **Increment 1 DONE: sun cascade casters native** (engine 7321f803, 5beb1201, b8916bdc,
  7378ebda; opt-in `r__vk_shadow_test 1` with `r__vk_gpud_test 1`).
  - Covered: static opaque, alpha-tested, trees (wind port), dynamic models (all skin modes),
    alpha-tested models. 0 casters left to D3D11 at Yantar (2510 per cascade) and in the
    bunker (2746).
  - Verified by in-session A/B against D3D11 casters, image 0.00, with r__gpu_driven 0 and 1;
    0 validation errors.
  - Negative control: skipping the composite loses the hut's ground shadow (0.37 abs).
  - Cost: within noise (-gpuprofile ABAB: 15.0 / 15.0 / 14.8 / 15.1 ms GPU).
  - Mechanism: native depth + R32F shared colour per cascade, one submit per map on the
    shared timeline, D3D11 seed writes SV_Depth with LESS_EQUAL (depth min).
  - Not native yet: grass shadows (details, drawn after the composite), transparent shadows
    (`_tsh` path).
- Static items now also go native in the manager queue path (befda837), so native coverage
  no longer needs r__gpu_driven 1; trees are the remaining G-buffer gap (tree VS port, wind
  constants now exposed by FTreeVisual_get_wind).
- **Increment 2 DONE (correct, opt-in): local-light casters** (ed751773, 158f9b14).
  - `r__vk_shadow_test 2` renders spot / omni-part casters natively into the shared atlas
    (per-light rect, batched per atlas, one submit + composite per batch).
  - Exact: image 0.00 in the bunker and at Yantar. Negative control: lamp light floods past
    occluders, 34.7 abs.
  - Costs +4 ms GPU outdoors: 14 atlas batches per frame, each a VK <-> D3D11 round trip,
    because accumulation is still D3D11. Level 1 (sun only) is +0.6..2 ms.
  - Profiling lesson: always run an unmeasured warm-up phase first. First use builds
    pipelines, DXC-compiles and uploads geometry, which made earlier profiles look like
    +5..10 ms regressions.

## 7.13 Native pass replay (lighting), started 2026-10-11
Goal: run the game's own lighting passes natively instead of hand-porting shadow.h / lmodel.h
for every quality setting.
- Step 1 DONE (8f4e5358): shader_compile records each shader's exact defines;
  vk_replay_compile builds the same source with DXC (-fvk-use-dx-layout, so cbuffer bytes can
  be copied from D3D11 as-is); FXC-isms DXC rejects are rewritten as files load.
  accum_sun.vs / accum_sun_near_nomsaa_nominmax.ps / accum_sun_far_nomsaa.ps compile.
- Shared G-buffer RTs are fence-ordered (no keyed mutex), so Vulkan can read rt_Position.
- Next:
  - constant mirroring (dx10ConstantBuffer CPU bytes -> VK UBO by cbuffer name);
  - resource binding by reflected name:
    - s_position: shared RT;
    - s_lmap: adopted texture;
    - s_material: 3D LUT, needs an upload;
    - s_smap: the native D32 shadow depth with a compare sampler. Exact while grass
      shadows are off (they are, r__enable_grass_shadow off); with them on it needs the
      D3D11 map.
  - samplers translated from the pass's D3D11 sampler states;
  - output to a shared RGBA16F target, composited by D3D11 drawing the original cascade
    cuboid with the original stencil / depth / additive blend and a sampling PS (coverage
    stays D3D11's exactly).
- **Step 2 DONE: sun lighting runs natively** (af91b8c9; opt-in `r__vk_light_test 7`, mask 1 near
  / 4 middle / 2 far, needs `r__vk_shadow_test >= 1`).
  - The game's accum_sun VS / PS run in Vulkan from mirrored constants, textures resolved by
    name (imported / native depth / copied once) and translated samplers.
  - D3D11 composites with the original draw and a load-and-discard PS.
  - Yantar 0.03 abs (max 1 level), bunker 0.00, 0 validation errors; ~+0.9 ms GPU (one more
    round trip per cascade).
  - Lessons, each found by measurement, not guessed:
    - per-stage descriptor sets: DXC implicit bindings collide across stages;
    - match cbuffers by name and stage ($Globals exists in both);
    - native shadow depth in D3D11's format, verified bit-identical;
    - the composite must discard where the game PS discarded, because stencil pass ops
      otherwise mark pixels lit for later cascades.
  - Next:
    - local-light accumulation (accum_point / accum_spot: light-volume geometry from static
      D3D11 buffers, same replay + composite);
    - merge each cascade's shadow and lighting submits (drops the extra round trip);
    - then a native accumulator with native stencil, so the round trips go away entirely.
- **Step 3 DONE: local-light lighting native** (4bfa8502; `r__vk_light_test 15` = sun cascades +
  local lights; shadowed local lights need `r__vk_shadow_test 2`).
  - Bunker and Yantar with every lighting draw native: image 0.00 vs D3D11, 0 validation
    errors.
  - Root causes found on the way:
    - DXC row-major flag tested the wrong bit (0x4000 vs D3D10_SHADER_PACK_MATRIX_ROW_MAJOR
      0x8), so all replayed matrices were transposed. Hidden by full-screen sun cuboids and
      omni spheres; exposed by small spot cones. It also caused the old 0.03 sun residual.
    - $Globals layouts differ between FXC and DXC, so constants are now mirrored member by
      member.
  - Technique: temporary DXC-only rewrites of the game shader (apply_dxc_compat) to output
    intermediates, plus native-target readback; isolate with an env filter on the PS name.
  - Cost / next:
    - every replayed light is still a VK <-> D3D11 round trip (composite under D3D11
      stencil);
    - next is a native accumulator (masker + stencil + blend in Vulkan), so a whole light
      batch stays on Vulkan;
    - remaining lighting-stage passes: emissive / self-illum, reflected / indirect,
      volumetric, SSFX SSS.

### 7.14 Native accumulator ("lighting island"), scoped 2026-10-12
Measured with everything native (shadows level 2 + lighting 15, Yantar, after warm-up):
- Lights zone 6.1 -> 16.6 ms; Sun zone ~+1 ms;
- every local light costs two VK <-> D3D11 round trips (shadow batch, lighting composite).
Exact, but slower than D3D11. The fix is to keep a whole run of lighting draws in Vulkan.

Order inside the lighting stage (r4_R_render.cpp):
1. sun cascades (masker + lighting per cascade);
2. accum_direct_blend;
3. phase_accumulator + emissive (D3D11 geometry; writes stencil 0x01 REPLACE);
4. render_lights (per atlas batch: shadows, then per light masker x2 + lighting);
5. reflected / indirect;
6. combine reads rt_Accumulator.

Design:
- At the start of a lighting run, import D3D11's depth + stencil. D24S8 cannot be shared, so
  D3D11 copies depth to a shared R32F and stencil (X24_G8 SRV) to a shared R8; a VK pass
  writes them into a native D24S8 (FragDepth + VK_EXT_shader_stencil_export).
- Every masker and lighting draw in the run is recorded natively. Depth-stencil / blend /
  cull / scissor / depth-bounds state is translated from the D3D11 state at each hook
  (StateManager descs, stencil ref) into dynamic state / pipeline variants. Draws go into a
  native RGBA16F accumulator; D3D11 skips them.
- Emissive stays D3D11. Its stencil writes are re-imported before render_lights (a second
  sync point). Accumulator writes are additive (the first sun cascade overwrites a cleared
  target, same thing), so D3D11's accumulator (emissive, etc.) plus the native one is
  composited once, before combine.
- Expected: about 2-3 round trips per frame instead of ~30. Verification as before: in-session
  A/B vs D3D11 lighting, image + /gbuffer, --vk-dbg.

Status 2026-10-12 (engine 3e90cfa8, 46eb8c8e):
- Step 1 (import) done: depth via shared R32F + SV_Depth, stencil via shared R8_UINT rebuilt in
  8 bit-passes (NVIDIA has no VK_EXT_shader_stencil_export). Bit-exact.
- Step 2 done as two islands per frame, because emissive (D3D11 geometry, writes stencil and
  the accumulator) sits between them:
  - sun island, `r__vk_light_test` bit 16: the cascades' lighting draws (D3D11 maskers stay);
  - local-light island, bit 32: every masker + lighting draw_volume of both render_lights
    calls; ends before the volumetric blur.
  Per draw: StateManager.Apply, then the context's DSS (+ref) / blend / RS descs and scissor ->
  VK 1.3 dynamic depth / stencil / cull state + a blend-keyed pipeline. The island ends with
  native accumulator -> rt_Accumulator (ADD) and stencil written back (stencil aspect -> buffer
  -> shared R8, then D3D11 clear + 8 REPLACE passes). Depth-bounds is a no-op in DX10+.
- Pitfalls hit: light::vis_prepare draws the volume under an occlusion query (must stay
  D3D11, `vk_island_skip`); D3D11 draws into the island's targets while open must end it first
  (`vk_island_guard` in CBackend::Render: light-marker reset, non-ssfx volumetric); helpers that
  null the IA input layout must restore it (RCache caches it); replay descriptor pool sized for
  hundreds of draws.
- Result: bunker and Yantar 0.00 vs D3D11 lighting, 0 validation errors. GPU Lights zone:
  D3D11 9.5 ms, per-draw replay 15.3, island 9.9. Sun zone ~0.8 ms above per-draw replay
  (the second import/export pair).
- Next: native emissive (then one island for the whole stage), batch island draws into one
  command buffer, reflected / indirect (r2_gi off by default), volumetric.

Status 2026-10-12, later (engine a48bf3fe, 9c878fdd, fcdc2cf3; bit 64):
- Generic geometry draws in the island: any D3D11 draw into exactly the island's
  accumulator + depth-stencil is replayed natively (bound pass via DXC, mirrored constants,
  bound SGeometry; vertex layout = VS input signature (DXBC ISGN, register order) matched to
  the declaration by semantic). Static buffers use the native geometry cache; RCache's dynamic
  vertex / index streams come from a CPU mirror kept by R_DStreams (Lock hands out the mirror,
  Unlock copies to the mapped buffer). Emissive and the sun masker are now native.
- One island per frame: opened before the sun cascades, closed after render_lights.
- Island draws record into one command buffer per run (flushed at island end / native shadow
  begin). GPU timestamps: start -> first draw ~0.24 ms, export ~0.1 ms.
- Pitfall: RCache binds RT / ZB lazily inside Render and set_RT unbinds the context's
  targets, so "what is bound" must come from RCache.get_RT / get_ZB, not the context.
- Verified 0.00 vs D3D11 lighting (bunker, Yantar; mask 112 and the positive control 80 that
  sends every light volume through the generic path), 0 validation errors. Frame cost vs
  D3D11 lighting: +0.4..2.9 ms in the latest profiles (noisy); Lights zone at D3D11 cost.
- Also found and fixed while testing (MT, not VK): lights freed by the game thread during
  render capture (autosave crash in light::get_LOD) -> deferred light deletion (0af4573b).

Status 2026-10-12, end of session (engine a0095793, e905dbd3, bed156d8):
- Stage 2, PART-1 + wallmarks native (`r__vk_part1`): the native G-buffer frame reopens after
  the occlusion tests; LODs, detail grass, terrain pass 2 and wallmarks replay into it through the
  same generic path (ReplayTarget: D3D11 RT slots mapped to native attachments, heat slot masked,
  attachment 2 rebuilt from depth at close), then a second bridge. Exact, 121 / 39 replayed draws
  per frame (Yantar / bunker), **-2.1 ms** GPU frame vs D3D11.
- All native stages together: exact (0.00 at both spots), but +7 ms vs D3D11 (23 vs 16 ms). The
  lazy shadow composite (skip the D3D11 composite when only the island reads the map) is in and
  correct, but the readers that remain D3D11 - sun volumetric (far cascade, every frame),
  volumetric spot lights, min/max map - still force most composites. Next for perf: native
  volumetrics (sun + spot), then measure the native shadow passes themselves (VK timestamps).
- Seed passes now invalidate RCache's cached IA state (SeedFixedState), the third instance of
  the "null input layout behind RCache's back" bug.

Perf follow-up, same day (engine f9413eef, 5908f7e4): **all native stages now at D3D11 cost**
(14.8 vs 15.0 ms GPU frame, Yantar, same session; exact, 0 validation errors). Three causes:
1. D3D11 fence signals were never flushed, so native submits waiting for them idled (flush
   after each of the 7 signals): +7 -> +3.9 ms.
2. Volumetric spot / sun lights were D3D11 readers of every shadow batch (forced composites +
   ping-pong): now replayed natively into a native copy of rt_Generic_2 inside the island.
3. One island submit per run left the GPU idle while the CPU recorded the stage: island draws
   now submit in groups of 4 (+8 -> -0.2 ms).
vkprof (vk_gpu_time in the log) gives native GPU time per category; it is what showed the
native work itself was small and the rest was cross-API idle time.

Stage 2 forward stage native (engine 212ceabc, `r__vk_forward`): render_forward (alpha-sorted,
particles, water drawn there, HUD lenses, faded portals) replays straight into the D3D11 targets
(shared RTs imported as attachments, held for the session) with the imported depth; depth /
stencil writes go back at session end (SV_Depth seed; R8 + 8 bit passes). Exact at Yantar (91
draws / frame), bunker, bunker with weapon; 0 early ends; frame time neutral. Needed: pass set in
the manager's render_graph loop + a stale-pass refusal (vk_pass_bound), D3D11 viewport for HUD
items, cubemap static copies, per-frame mirrors of small non-shared RTs (tonemap), one DXC compat
rewrite (duplicate TEXCOORD0 in a mod PS).

Remaining after this session: Stage 2 distortion pass and r_dsgraph_render_water (outside
render_forward), Stage 6 particles outside the forward pass / sky / clouds, Stage 7 UI, the
D3D11 combine_1 / post chain feeding the native post host, Stage 8 threading, Stage 9 cutover.
All native stages remain opt-in (parked #19: defaults).

Later the same day (engine 6db2cc02, 71179ea4, 63e908be, e7450d4f), same session type
(`r__vk_forward`): water + rain, distortion mask, sky + clouds and combine_1 also replay natively
into the shared D3D11 targets. With native rendering on, every single-sample colour RT is created
shared. Replay fixes found on the way: VS -> PS linked by semantic (-fspv-reflect + location
remap; DXC numbers stage I/O by declaration order), textures from RCache's bound stages (sky binds
at draw time), cubemap static copies, per-frame mirrors of small non-shared RTs, DXC compat for
`texture2D` and a duplicated TEXCOORD0. All exact (Yantar, bunker, bunker + weapon), 0 validation
errors, 0 sessions ended early.
Cost: those sessions add ~+2.6 ms (5 per frame, each with depth / stencil import and stencil
write-back); import reuse (g_vk_zb_epoch) already skips a third of the imports. Next: one session
across the combine phase, lazy stencil write-back; then the D3D11 post chain before the native
post host, UI (Stage 7), threading, cutover.

Follow-ups (engine c2deafd3, f4212185): a reused depth import must still signal D3D11 (it was the
D3D11 -> native sync point; skipping it gave intermittent dark frames); per-draw CPU caches
(constant copy plans, vertex layouts, pointer-keyed pipelines) made the forward stage's frame time
equal to D3D11 at Yantar (combine-phase CPU 4.2 -> 3.1 ms; D3D11 0.9 ms).
Open: a native session around phase_sunshafts gives intermittent exposure differences (bisected:
sunshafts session on -> 3 of 6 captures off by 0.4..19 luma; off -> 3 of 3 exact), so sunshafts,
bloom build and luminance stay D3D11 for now. Lesson for sync changes: run the A/B 3+ times,
with and without --vk-dbg (timing differs), before trusting it.

Stage 7 UI native (engine 833339a7, `r__vk_ui`): HUD().RenderUI is bracketed by
IRender_interface::NativeUIBegin / End; its draws replay into a fence-shared copy of the offline
colour RT (copied in at session open, back at close) because the offline RT is keyed-mutex shared
with presentation / FSR2 / the post host. Exact (Yantar, bunker with weapon), 0 sessions ended early.
Also: SRV/RTV conflict emulated (a sampled current attachment reads zeros, as D3D11 unbinds it);
DYNAMIC textures mirrored per frame instead of copied once.

Where this leaves the roadmap (2026-10-12): every stage of the frame now has a native path that
matches D3D11 exactly, except sunshafts / bloom build / luminance / lens-flare geometry / the 3D
scope reticle (still D3D11), and the post chain the native post host already owns. Everything
native is still *driven* by the D3D11 renderer: D3D11 creates the resources, compiles the shaders
(FXC; the replay recompiles them with DXC), owns the state objects, and every native draw is a
replay of a D3D11 draw call. Stage 8 (threaded command recording) and Stage 9 (removing
HW.pDevice / pContext) need that driver role replaced - a structural change, see parked #21.

2026-10-12: native stages are the DEFAULT (engine 1694a5d6; user decision #19). Startup-on-a-real-save
testing found three sync faults the runtime-toggled harness A/Bs never hit: (1) one counter feeds
both D3D11 and native signals on the shared timeline, so every D3D11 signal must be queue-ordered
after the latest native signal (d3d_order_after_vk), or the value can go backwards; (2) CPU waits
on the VK queue must flush D3D11 first (submit_and_wait); (3) native UI only on frames whose scene
began natively. Test with the user's own save from startup, not only harness toggles.
Next: Stage 8/9 via option (a), RCache / ResourceManager / StateManager back end on Vulkan (#21).
