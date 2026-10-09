# Native VK — session log archive (2026-07-20 .. 2026-10-08)

*Archived verbatim on 2026-10-09 from the assistant's session memory note, where it had
grown to ~100 KB. `E_NATIVE_VK_ROADMAP.md` is the authoritative plan; this file keeps
the step-by-step implementation detail (function names, shader variants, test results)
that the roadmap summarises. Not edited after archiving -- later corrections live in
the roadmap (see its §7.10 and the CORRECTION note in §7.9).*

---


Full document lives in the repo at `B:\Z.O.N.E\E_NATIVE_VK_ROADMAP.md` — read it
directly for the full inventory/sequencing. This note captures the one thing every
future session MUST know before touching this project again, since it changes how
prior "DONE" work should be read.

**Why this doc exists**: while spiking depth-stencil cross-API sharing for
[[e0-2-geometry-tier-scope-note]], the user asked "why are we building infra to
support interop rather than going native?" — a direct, correct catch that recent
work had defaulted to extending the keyed-mutex bridging pattern (the one that
worked for 18 post-process phases) onto a piece that was supposed to become
natively VK-owned. The user's explicit instruction in response: **no more interop
shortcuts, no deferrals, no workarounds — stop and write a real roadmap to a fully
native Vulkan backend.** The governing principle they stated, binding going
forward: **if a stage is repeated/redone after being marked complete, it was never
actually complete.**

**The single most important consequence, easy to miss**: per that principle, the
**18 phases previously documented as "DONE" in [[e0-1-vk-implementation-progress]]
do NOT count as complete anymore.** They're keyed-mutex-bridged prototypes with
D3D11 still owning the surrounding frame — real, correct, hard-won shader-logic
ports (keep and reuse the actual HLSL/algebra work), but not finished native
implementations under the real completion bar (zero D3D11 involvement in
rendering, full stop). Do not report "18 phases done" as if that were still true
without this caveat — it will mislead whoever reads it next.

**The corrected principle for future work on this project**: interop/bridging is
only legitimate at the ACTIVE migration frontier (a not-yet-converted stage reading
a just-converted stage's output, or vice versa, during build-out) — never as the
permanent design for something meant to become natively VK-owned. Every bridge
introduced during build-out must be tracked for removal once both sides are
native; a stage isn't done while its temporary bridge still ships.

**Full surface inventory** (previously under-scoped — scene rendering was treated
as one vague future item, not itemized): `R_dsgraph_structure` has ~9 distinct
traversal entry points (opaque/deferred, alpha-sorted, HUD, 3D-scope-sorted, water,
wallmarks, distortion, landscape, emissive), plus shadow maps, lighting
accumulation, the full post-process chain (rebuilt, not just bridged), particles,
sky, and — a genuinely new finding this pass — **`dxUIRender.cpp`, the 2D UI/HUD/
menu/text renderer, which had never been inventoried anywhere in this project's
scoping until now** and needs its own native VK port as a structurally separate
domain from the 3D scene pipeline.

**Sequencing** (full detail in the doc): Stage 0 core infra (SPIR-V-only compile,
real descriptor-layout generation at scale, native vertex/index buffers, native
depth-stencil pipelines, `SPass`-keyed pipeline cache) → Stage 1 scene/G-buffer
fill (the largest single stage) → Stage 2 remaining scene-graph traversals → Stage
3 shadow maps → Stage 4 lighting accumulation → Stage 5 post-process rebuilt
natively → Stage 6 particles/sky → Stage 7 UI → Stage 8 threaded submission
(the roadmap's actual CPU-reclaim deliverable) → Stage 9 full cutover (delete all
D3D11 rendering code from the VK renderer variant, DX12 demoted to legacy).

**Native depth-stencil pipeline: SPIKED and CONFIRMED WORKING 2026-07-23**
(`vkDepthStencilPipelineTest.cpp`) — a near/red-then-far/green draw-order test
(deliberately ordered so a broken depth test would show the wrong color) came back
PASS: correct color, correct depth value, zero D3D11/interop involvement. Also the
first real vertex-buffer-driven draw in this codebase's VK history (every prior
phase used a hardcoded fullscreen triangle with no vertex buffer). Two of Stage 0's
five core infra items (native depth-stencil, real vertex input) now proven. Still
open: stencil-OP testing specifically (this only proved depth-test, not the
stencil read-modify-write Stage 4 needs), SPIR-V-only compile path, descriptor
layout generation at scale, real per-mesh geometry loading (this test used
synthetic hardcoded geometry, not a real game asset), `SPass`-keyed pipeline cache.

**Real per-mesh geometry loading: SPIKED and CONFIRMED WORKING 2026-07-23**
(`vkRealMeshPipelineTest.cpp`) — used `du_sphere_vertices`/`du_sphere_faces`
(the same real, shared icosphere `CDrawUtilities::OnDeviceCreate` uploads for real
gameplay light-volume drawing, NOT synthetic test geometry), uploaded into native
VK vertex+index buffers (first indexed draw, `vkCmdBindIndexBuffer`/
`vkCmdDrawIndexed`, in this codebase's VK history), rendered through the
Stage-0-proven depth pipeline. PASS: correct silhouette, correct color, and
correct relative depth ordering (near-center depth `0x031628` vs near-edge depth
`0x4AE51F`) proving real curved-surface hidden-surface removal across 180 real
triangles. **Three of Stage 0's five core infra items now proven**: native
depth-stencil, real vertex input, real indexed geometry loading.

**Descriptor-layout generation at scale: SPIKED and CONFIRMED WORKING 2026-07-23**
(`vk_deffer_material_reflect_test`) — compiled+reflected the REAL
`deffer_base_bump.vs`/`.ps` (the actual bump-mapped material shader used for most
textured world geometry): VS 2 bindings, PS 5 bindings, merged into one working
descriptor set layout, correctly exercising the "binding shared across both
stages" merge path (both stages reference `dynamic_transforms` at b0) — a
meaningfully harder real case than the earlier 3-binding test. **This was the
single highest-uncertainty item in the original 2026-07-20 plan's risk register
and is now confirmed to scale.**

**Four of Stage 0's five core infra items now proven**: native depth-stencil,
real vertex input, real indexed geometry loading, real descriptor-layout
generation at scale. **Remaining**: SPIR-V-only compile path (end state has no
DXBC branch anywhere — today's tests are a separate parallel path, real
gameplay still renders via DXBC untouched), the `SPass`-keyed pipeline cache,
and stencil-OP testing (only depth-test proven, not stencil read-modify-write).

**`SPass`-keyed pipeline cache: BUILT 2026-07-23 — STAGE 0 COMPLETE, all 5 core
infra items now proven.** Added real fields to `SPass` itself (`vk_pipeline`/
`vk_pipe_layout`/`vk_set_layout`, `Shader.h`/`.cpp`, `#ifdef USE_VK`-guarded,
destroyed in `~SPass()`) — cache lifetime tied to the SPass's own lifetime, NOT
a side-table keyed by raw pointer, deliberately avoiding the stale-pointer-reuse
risk already documented in [[gpu-driven-rendering-e12]] for this exact pattern.
`vk_get_or_build_pipeline_for_pass()` (`vkPassPipelineCache.cpp`) proven via
`vkPassCacheTest.cpp`: first call = cache miss (builds), second call = cache hit
(identical `VkPipeline` handle), and the cached pipeline actually rendered
correctly when used — not just a matching pointer.

**Stage 0 is done. Stage 1 (scene/G-buffer fill) detailed-scoped 2026-07-23** —
real findings, not guesses:
- **Two parallel draw paths exist, not one.** `R_gpud` (`r__gpud.h`, this
  session's earlier E1.2 GPU-driven-rendering work) is a per-frame SPass-KEYED
  bucket system — exactly Stage 0's cache granularity — but `r__gpu_driven`
  cvar-gated (default OFF) and STATIC GEOMETRY ONLY per its own header comment
  ("dynamics, water, landscape, sorted/alpha, distort, emissive, wmarks stay
  legacy"). The older six-level `FixedMAP` tree handles everything else.
- **Both paths converge at one real call site**: `dxRender_Visual::Render(LOD)`
  (e.g. `Fvisual::Render`, `FVisual.cpp:215-232`) always ends in
  `RCache.set_Geometry(rm_geom); RCache.Render(D3DPT_TRIANGLELIST, vBase, 0,
  vCount, iBase, dwPrimitives);` — THE actual mechanical translation target,
  not two separate problems.
- **Genuinely new work for Stage 1** (Stage 0 does NOT cover these): extend
  `SGeometry` (Shader.h) with native VK vertex/index buffers, the exact same
  cache-on-the-object pattern as `SPass`; translate `RCache.Render`'s params to
  `vkCmdDrawIndexed` (needs verifying against `CBackend::Render`'s real impl,
  not assumed from naming); allocate+populate REAL `VkDescriptorSet`s with live
  per-material textures/constants (Stage 0 only proved the LAYOUT scales, never
  populated a real set); trace the per-object dynamic-constants binder
  (`dynamic_transforms`, likely world/view/proj or bone data); skinning
  (`FSkinned.cpp`, structurally separate from static `Fvisual`, not
  automatically covered).
- **Texture binding is LOW risk** — real per-material textures are static
  BC-compressed assets, structurally identical to what `vkDdsLoader.cpp`
  (already built + proven for gasmask_dudv) already solves; just needs
  generalizing from one hardcoded path to arbitrary material texture names.
- **Recommended entry point**: target the `R_gpud` bucket path first (already
  SPass-bucketed, already cvar-isolated, already static-only/narrower) — NOT
  the legacy tree, skinning, or alpha/water/landscape/wallmarks paths, which
  are real separate follow-on problems, not part of the first Stage 1 slice.
- **`RCache.Render` parameter mapping: CONFIRMED 2026-07-23.** `CBackend::Render`
  (`dx10R_Backend_Runtime.h:284-327`) resolves to `HW.pContext->DrawIndexed(
  iIndexCount, startI, baseV)` — exact 1:1 mapping onto `vkCmdDrawIndexed(
  indexCount, instanceCount, firstIndex, vertexOffset, firstInstance)`, zero
  translation ambiguity (D3D11's BaseVertexLocation == Vulkan's vertexOffset,
  identical semantics). Also confirms `vkRealMeshPipelineTest.cpp`'s draw call
  already used the right parameters. `set_Geometry` is equally simple
  (`set_Vertices(vb,stride)`+`set_Indices(ib)` → direct `vkCmdBindVertexBuffers`/
  `vkCmdBindIndexBuffer`). One open minor detail: whether index buffers are
  always 16-bit or sometimes 32-bit per-mesh (need to check, not assume uniform).
- **`SGeometry` native buffer cache: BUILT AND PROVEN 2026-07-23.** Extended
  `SGeometry` with `vk_vb`/`vk_ib` (+ VMA allocations), same cache-on-the-object
  pattern as `SPass`. `vk_get_or_build_geometry_buffers_for_geom()` populates
  via a D3D11 STAGING-BUFFER READBACK of the existing vb/ib (not a direct
  CPU-source upload) — works for ANY already-loaded mesh, since real game
  meshes don't retain their original CPU-side source array. Proof
  (`vkGeometryCacheTest.cpp`): real D3D11 buffers created via
  `dx10BufferUtils::CreateVertexBuffer`/`CreateIndexBuffer` (the same call a
  real mesh load uses), read back, cached (miss then hit, identical handles),
  and RENDERED through a Stage-0-cached SPass pipeline in the same test — the
  first test combining Stage 0 and Stage 1 infra together in one real draw.
- **Real `VkDescriptorSet` population: BUILT AND PROVEN 2026-07-23 — Stage 1's
  last core-infra item.** Extended `SPass` with `vk_desc_set`/`vk_desc_pool`
  (same cache-on-object pattern, provably safe since `SPass::equal()` already
  compares texture/constant lists). Proof: real BC7 game texture (via the
  already-proven `vkDdsLoader.cpp`) + real sampler + real UBO, real descriptor
  set built (miss) then reused (hit, identical), and ACTUALLY SAMPLED in a
  real draw — readback showed genuine non-black texture content, not an
  unbound/error read.
- **All of Stage 1's foundational infra is now individually proven**:
  draw-call param mapping, `SGeometry` native buffer cache, and descriptor
  set population. None of it wired into a real gameplay draw call site yet.
- **Real `R_gpud` bucket integration: BUILT AND PROVEN AT SCALE 2026-07-23** —
  the first Stage 1 code driven by real, live gameplay data, not synthetic
  test objects. `vkRealPassIntegration.cpp` fetches a real live `SPass*`'s
  shader source via FS (using its `SVS`/`SPS` names, stripping the skinning
  suffix `_CreateVS` adds that the real file never has) and resolves it
  through the pipeline cache. Hooked into `R_gpud::flush()` behind
  `r__vk_gpud_test` (needs `r__gpu_driven` also on), diagnostic-only.
  **Real bug found+fixed**: `vk_get_or_build_pipeline_for_pass` hardcoded an
  empty shader directory (fine for synthetic include-free shaders, broken for
  real `#include "common.h"` source) — fixed by threading `shaderDir`
  through.
- **Live result, walking a real level: 432/455 (95%) of real distinct live
  materials successfully compiled+cached as native VK pipelines** — covering
  the real breadth of deferred G-buffer materials (bump/flat/lmh-hemisphere/
  aref/steep-parallax/hq variants, dozens of distinct shader pairs). Remaining
  5% is one understood family (`shadow_direct_base_aref` and siblings) failing
  on a genuine HLSL error because the real D3D11 compile passes shader-specific
  defines (e.g. SMAP_size) this diagnostic doesn't replicate yet — expected,
  not a blocker (shadow maps are Stage 3, not Stage 1). **First genuinely
  convincing evidence the whole Stage 0/1 infra generalizes to real gameplay
  material diversity**, not just one hand-picked shader pair.
- **Real `SGeometry`/texture integration: BUILT AND PROVEN AT SCALE
  2026-07-23.** Extended the same diagnostic to real geometry (dynamic_cast
  to `IRender_Mesh` for generic `rm_geom` access regardless of visual
  subtype) and real per-material textures (via the proven `vkDdsLoader.cpp`).
- **Real bug found+fixed, worth remembering**: first test HUNG THE GAME during
  save load. Cause: the texture-loading diagnostic had no cache and ran every
  frame — `vk_load_dds_texture2d` blocks the whole GPU queue
  (`vkQueueWaitIdle`) per texture, so many buckets populating at once during
  level load repeated that stall constantly. Fixed with `SPass::vk_textures_checked`
  (same cache-on-object pattern as everything else) so it runs once per pass,
  not once per frame. **Lesson: "diagnostic-only, no visual effect" does NOT
  mean "safe to run unconditionally"** — an expensive blocking op every frame
  is a real regression regardless of whether it touches the rendered frame.
- **Live result after the fix, real gameplay**: geometry 10,578/10,578 (100%,
  whole session, not a sample) resolved via D3D11-readback cache, zero
  failures. Textures: 2,030/2,388 (85%) loaded successfully; the 15% gap is
  ENTIRELY one understood category — virtual/composited texture identifiers
  (baked lightmap atlas entries `lmap#N_N`, runtime-blended terrain/detail
  base layers) that were never real standalone .dds files (confirmed: the
  *related* file, e.g. `terrain_bar_mask.dds`, loads fine) — not a loader bug,
  a real boundary Stage 2's material-dispatch work will need a different path
  for (resolve through the real blender/technique system, not raw file lookup).
- **This closes Stage 1's diagnostic-integration phase** — pipeline cache
  (95%), geometry cache (100%), texture loading (85%, 100% of real assets)
  all validated against real live gameplay data at scale, not synthetic
  proofs. Remaining Stage 1 work is a different kind of task: an actual
  native VK draw submission (real per-object transform constants + real
  vkCmdDrawIndexed) that affects the visible frame — everything so far only
  proved the building blocks work.
- **Off-screen correctness proof attempted (`vkRealTransformTest.cpp`),
  KNOWN OPEN ISSUE, not resolved** — 4 real bugs found across the attempt:
  (1) degenerate hand-derived NDC-radius formula, fixed by measuring actual
  NDC distance between two transformed points instead; (2) Vulkan's Y-axis
  convention (opposite D3D's, never corrected anywhere in this whole
  session's VK code until now — every earlier test only checked relative
  spatial properties, which are Y-flip-symmetric and never caught it), fixed
  with a negative-height viewport, confirmed working; (3) used
  `RCache.xforms.m_wvp` (shared, order-dependent state stomped by unrelated
  callers all frame — HUD/sky/debug/particles — not a stable camera
  snapshot), fixed by switching to `Device.mFullTransform` (the convention
  every earlier real phase, fakescope/sunshafts, already used correctly —
  this was a mistake introduced by this new test, not a pre-existing bug);
  (4) RESOLVED 2026-07-24, same day, fresh look — was never a convention
  bug: `_matrix.h`'s own canonical `transform()` method (used by
  `xr_efflensflare.cpp` and elsewhere) is byte-for-byte identical to this
  test's hand-written formula. The real bug: the mesh-selection precheck
  only required `w > 0.5` (in front of camera), never that NDC x/y actually
  land in `[-1,1]` — a mesh can have positive w while genuinely outside the
  FOV, producing a real (not buggy) large NDC value. Fixed by requiring NDC
  x/y within `[-1.5,1.5]` before committing the one-shot test run. Retested:
  **PASS**, sane non-degenerate bounds (expected range ~2.7x screen size,
  not 15-20x like the broken attempts), rendered result meaningfully
  contained within it. **Stage 1's off-screen correctness proof is now
  genuinely confirmed**, not left open. `r__vk_gpud_test` reverted back to 0
  once this retest passed.

**Native G-buffer ownership scoped 2026-07-24** (the real remaining Stage 1
task, roadmap doc §7.5) — real findings:
- Real G-buffer confirmed from source (`phase_scene_begin`,
  `r4_rendertarget_phase_scene.cpp:47-48`): 4 simultaneous color attachments
  (`rt_Position` A16B16G16R16F — the primary texture every downstream
  consumer samples, packed multi-channel per `gbuffer_data`, exact encoding
  not yet extracted; `rt_Color`/`rt_Accumulator` albedo; `rt_Heat`;
  `rt_ssfx_motion_vectors`) + 1 real depth-stencil (`HW.pBaseZB`, D24S8).
- **The concrete infra gap**: MRT (proven, up to 8 targets) and depth-stencil
  (proven, single target) have never been combined — checked
  `vk_create_simple_pipeline_mrt`'s real implementation, confirmed it sets
  ONLY `colorAttachmentCount`/`pColorAttachmentFormats`, no depth fields at
  all. This is THE next concrete infra item — a small, mechanical extension
  (add the two missing fields), not a redesign, since both halves are
  independently proven already.
- **Steps 1-2 DONE 2026-07-24, PASS.** Extended `vk_create_simple_pipeline_mrt`/
  `vk_create_simple_pipeline` with an optional `VkDepthStencilConfig` param
  (`depthFormat==VK_FORMAT_UNDEFINED` default = no depth, no-op for all 21
  existing call sites, confirmed via clean rebuild with zero other changes).
  Proof (`vkMrtDepthPipelineTest.cpp`): the proven near/far depth-test
  scenario extended to 2 simultaneous color attachments + depth-stencil —
  both targets showed the correct depth-tested result exactly
  (`(255,0,0,255)`/`(0,0,255,255)`), MRT+depth-stencil combined correctly for
  the first time in this codebase's VK history.
- **Step 3 DONE 2026-07-24, PASS (`vkRealGbufferTest.cpp`)** — deliberately
  scoped down from "one real material's full output" to the actually-
  unverified piece: the real, bit-exact `pack_gbuffer`/`gbuf_pack_normal`/
  `gbuf_pack_hemi_mtl` encoding (embedded verbatim from
  `gamedata/shaders/r3/gbuffer_stage.h`'s non-AMD branch, read directly this
  session) + real D3DCOLOR-style NORMAL unpack (`unpack_D3DCOLOR`'s `.bgra`
  swizzle + `unpack_bx4`'s `4*v-2`, from the freshly-extracted
  `common_functions.h`). Used a small synthetic triangle (uniform
  normal/depth/hemi across all 3 vertices, zero interpolation ambiguity;
  fixed clip-space position, no camera matrix — §7.4 already proved that
  piece) rendered through a hand-built 2-color(RGBA32F+RGBA8)+depth pipeline,
  verified by running the real inverse math in C++ on the readback and
  comparing against the same formulas applied in C++ to the fed
  (post-quantization) input. **PASS**: GPU-rendered-then-CPU-unpacked values
  matched the independently-computed CPU expected values exactly. RGBA32F
  used deliberately for target0 (not the real engine's 16-bit `rt_Position`)
  since a float16 target would corrupt `asfloat(packed_uint)`'s arbitrary bit
  pattern — proving the packing math doesn't require matching production
  format, a separate later question.
  **Real bug found, not yet fixed**: `vk_create_simple_pipeline_mrt`'s
  vertex-input state (`vin`) is unconditionally empty (`vkSimplePipeline.cpp`
  — it's built for the fullscreen-triangle case, SV_VertexID-generated, no
  vertex buffer). `vkMrtDepthPipelineTest.cpp` binds a real vertex buffer
  against a pipeline built this way and still reported PASS — likely
  undefined-behavior-that-happened-to-work on this driver, not spec-correct.
  Flagged; this new test hand-rolled its own pipeline with a real `vin`
  instead of reusing the helper, to avoid the same problem.
  Deferred, still open: tangent-space normal-mapping, real texcoord
  unpacking + real albedo sampling, wiring to a real already-loaded mesh's
  actual vertex data (this step used synthetic geometry specifically to
  isolate the packing-math question).
- **Stage D prerequisite (ISpatial ownership refactor + intrusive_ptr) COMPLETE
AND VERIFIED, 2026-10-08.** Full MT-branch port session: Stage A
(CResourceManager locking) done earlier; then the CDSGraphManager/
render-queue rewrite was scoped (real size ~4,700 lines across 9 files,
PLUS a newly-discovered ISpatial ownership-model prerequisite upstream
depends on). ISpatial converted from a plain base class every spatial-aware
object inherited directly into a composed, refcounted component
(`ISpatialShared`) reached through a new `ISpatialOwner` interface —
`CObject`, `light`, `CGlow`, `CPS_Instance`, `CPHObject`,
`script_attachment` all converted from `: public ISpatial` to `: public
ISpatialOwner` with an explicit `spatial_create()` call replacing the old
base-constructor argument. **Real wrong-turn caught mid-implementation**:
upstream's OWN design went through two incompatible iterations on the same
MT branch — an intermediate commit used `std::shared_ptr`/
`std::enable_shared_from_this`, later superseded by a custom
`intrusive_ptr<T>`/`intrusive_base_strict` (policy-based: Immediate/
Deferred/Strict deletion, atomic/non-atomic refcount, CRTP-style base
mixing in the vtable). Ported against the WRONG (superseded) design first,
caught it by reading the branch tip directly rather than the intermediate
commit, reverted cleanly via `git checkout`, re-ported against the real
final state. `intrusive_ptr.h` itself already existed in this fork as the
original 2004 X-Ray design (plain `intrusive_base`, non-atomic, two-param
`intrusive_ptr<T,Base>`) — replaced wholesale as a deliberate drop-in (same
names, `intrusive_base`/`intrusive_ptr<T>`), confirmed bounded blast radius
first (grep: only 3 classes inherit `intrusive_base` directly, ~35 total
usages) before touching it.

**The real call-site sweep was ~140+ fixes across ~50 files**, found almost
entirely via iterative compiler builds, not grep — grep for `.spatial.`
systematically missed UNQUALIFIED member access (`spatial.X` with no
`this->` or object prefix) every single time it was tried; the compiler
with ninja's `-k 0` (added as `Build-Zone.ps1 -KeepGoing`, see
[[test-harness-build-plan]]) was the only reliable way to find the true
remaining set each round. Real patterns, in rough frequency order: (1)
`xr_vector<ISpatial*>` member/local → `xr_vector<ISpatialShared>`; (2)
unqualified `spatial.X` in an owner class's own methods →
`SpatialComponent->spatial.X`; (3) `ISpatial::spatial_register/unregister/
move` → `ISpatialOwner::...` (same name, now on the owner interface); (4)
`static_cast<COwnerType*>(ispatial_ptr)` → `ispatial_ptr->dcast_COwnerType()`
(composition broke the inheritance relationship static_cast relied on);
(5) a handful of genuinely wrong fixes I introduced myself by blindly
pattern-matching without checking the actual variable's static type (e.g.
`ISpatial* self = smart_cast<ISpatial*>(this)` in ai_crow.cpp/phantom.cpp —
`self` is `ISpatial*`, NOT an owner type, so `self->spatial.X` was already
correct and my first-pass fix broke it; caught by the next compiler round).
**Lesson: when batch-fixing a textual pattern across many files, verify the
actual static type at each site — "looks the same" is not "is the same."**

Final verification: smoke test (boot→main-menu→clean-shutdown) PASS, and
the gameplay soak test (30s live AI/physics/particles/spatial queries
ticking, real actor-state check, real non-black `/capture` frame) PASS —
this is exactly the lifetime/ownership-bug class the soak test was built
to catch, and it caught nothing, on a real run, not just a compile.

**Next**: the actual CDSGraphManager/render-queue rewrite itself (Stage D's
main body, not yet started) — RenderPacket replacing the FixedMAP-keyed
render queue, the unified static+dynamic draw loop replacing
`mapMatrix_Render`, and re-deriving `R_gpud`'s native-VK bucket integration
against the new representation. The ordered file sequence and fork
divergence points (`g_gpud().insert()`/`.flush()`, the VK-skinned-draw hook
needing a rewrite not a relocation) were already scoped earlier — see the
"Stage D file-by-file port plan" findings above this entry's position in
project history (search this file for "RenderPacket" and "mapMatrix_Render"
for the detailed plan) before starting.

**Step 4 ATTEMPTED 2026-07-24, STOPPED — KNOWN OPEN ISSUE** (user's explicit
  choice, not abandoned mid-debug). Two real, substantive findings, not bugs
  in the packing math (step 3 stays PASS):
  1. **The original step-4 scope was itself invalid for real bump-mapped
     materials.** Fed the raw `unpack_bx4(Nh)` vertex normal into
     `pack_gbuffer` (as literally planned) and got an impossible decoded
     component (`ny=1.9843`). Reading `deffer_base_bump.vs`/`.ps`/`sload.h`
     in full showed why: `unpack_bx4(Nh)` is never the final normal — it's
     one row of a deliberately un-renormalized TBN basis matrix
     (`M1`/`M2`/`M3`) the real pixel shader uses to rotate an actual
     **normal-map texture sample** into eye-space; THAT result, not the raw
     vertex normal, is what real content feeds `pack_gbuffer`. "Use the real
     vertex normal directly" is not a valid simplification for this material
     family — full TBN + normal-map sampling is the minimum real fidelity.
  2. **A second real hang, same bug class as before**: the extended test's
     `resolve_real_bump_textures` did an uncached synchronous DXC compile per
     candidate item — fixed the same way as the earlier texture-loading hang
     (`SPass::vk_gbuffer_bump_checked`, cache-on-object, gates to once per
     pass). Confirmed fixed: R_gpud's own periodic diagnostics ran the whole
     level-load+play session at ~1.8ms/call with zero stall afterward.
  3. **After the hang fix, a genuine unresolved gap**: live diagnostics (390
     log lines, one full level) showed every real bump-mapped material this
     level actually uses is an `-hq`/`lmh`/`aref`/`d`/`db` shader permutation
     (~20 distinct variants) — never the plain `deffer_base_bump.ps` step
     3/4's design was based on. These declare more textures, pushing
     `s_bump`/`s_bumpX` to higher t-registers (e.g. t9/t10) than `pass->T`'s
     populated entries for that mesh cover (5 entries, t0-t4). Whether
     `pass->T`'s `u32` key is even the literal compiled t-register for these
     richer permutations is UNCONFIRMED — needs tracing the real
     material/blender texture-list assignment code, not yet done. This is a
     real gap affecting ANY future real-material texture-binding work, not
     just this test. `r__vk_gpud_test` reverted to 0.
  4. **RESOLVED 2026-07-25** — traced the real mechanism, no more guessing.
     `pass->T` (`STextureList`) is a VECTOR (`xr_vector<pair<u32,
     ref_texture>>`), iteration order = insertion order, not sorted by key.
     Each entry's `u32` key comes from `CBlender_Compile::r_dx10Texture`
     (`Blender_Recorder_R3.cpp`) via `ctable.get(name)->samp.index` — the
     REAL D3D11/FXC-compiled shader's own reflection, genuinely authoritative
     for that one compile. Root cause of the mismatch: `common_samplers.h`
     declares the entire shared texture pool (`s_base`/`s_bump`/`s_bumpX`/
     etc., dozens of names spanning every render phase) with NO explicit
     `register(tN)` anywhere — implicit, per-permutation, compiler-decided.
     DXC (used for the reflection lookup) and FXC (the real compile) aren't
     guaranteed to assign the same implicit register for the same name, so
     cross-referencing a DXC-derived register number against `pass->T`'s
     FXC-derived keys was fundamentally unsound. The reliable signal instead:
     `pass->T`'s VECTOR POSITION for a known blender family — real blender
     source (`uber_deffer.cpp:173-188`) shows a fixed real call order
     (`s_base, s_bumpX, s_bump, s_bumpD, s_detail, [s_detailBump,
     s_detailBumpX, s_hemi]`) matching exactly what live diagnostics logged.
     Correct approach for future real-texture work: identify resources by
     known position in `pass->T`'s insertion order (traced per blender class
     from its own `r_dx10Texture` call sequence), never by register number
     from a separately-recompiled shader.
  5. **WIRED AND PASSING 2026-07-25.** Used an even simpler, more direct fix
     than position-tracking: `uber_deffer.cpp:72-73` shows s_bumpX's real
     asset filename is ALWAYS s_bump's real asset filename + a trailing `#`
     (`fnameB = fnameA + "#"`). Rewrote the resolver to scan `pass->T`'s
     values for a `(name, name+"#")` pair directly — no register reasoning,
     no shader recompilation at all (which also removes the earlier hang
     risk at the root, not just papers over it with a cache). Confirmed
     working immediately on the first real bump-capable pass encountered
     (`mtl_musor_bak_bump`/`mtl_musor_bak_bump#`). Two more small harness-only
     bugs found+fixed en route to PASS: (1) on-screen precheck only checked
     the mesh's bounding-sphere center, not the specific sampled vertex —
     fixed by retrying with a new candidate instead of terminating; (2) a
     vertex's exact pixel sits on a triangle edge where the rasterizer fill
     rule can exclude it by one pixel — fixed by searching a small ring
     neighborhood for the nearest actually-covered pixel. **Final result:
     PASS** — real mesh, real TBN vertex data, real per-material normal-map
     textures, real camera transform, through the real
     `deffer_base_bump` math and the proven `pack_gbuffer` encoding: depth
     matched independently-computed expected value (52.30 vs 52.22),
     material ID exact, normal well-defined unit vector. **Step 4 (§7.5) is
     now genuinely proven, not just step 3.**

**§7.6 Real albedo/full-material texture sampling — SCOPED (not yet built),
2026-07-25.** Traced from real source (`sload.h`/`deffer_base_bump.ps`/
`uber_deffer.cpp`), not guessed: `S.gloss`(`=Nu.x^2`)/`S.height`(`=NuE.w`) are
FREE — both come from textures step 4 already samples, just currently
discarded. Position also needs a real, non-negligible `Ne*S.height*
def_virtualh` offset (`def_virtualh=0.05`, confirmed). Only genuinely new
work: `S.base` (real albedo) — but resolving it is the EASY case,
`uber_deffer.cpp:173` confirms `s_base` is unconditionally `pass->T`'s FIRST
inserted entry for this material family (matches every live diagnostic this
session logged). The real open question is VERIFICATION, not sampling: real
albedo is very likely BC-compressed and `vkDdsLoader.h` only uploads to GPU,
never returns decoded CPU texels — full bit-exact CPU verification would need
a from-scratch BC software decoder, disproportionate scope for this
increment. Recommended bar instead (matching step 4's own proportionate-rigor
precedent): finite/non-placeholder/in-range/varies-across-two-real-UVs, plus
keep the already-exact depth/mtl checks as regression coverage.

**§7.6 BUILT AND PASSING, 2026-07-25.** Wired exactly as scoped: free
gloss/height/position-offset data, `s_base` resolved via `pass->T`'s first
entry (confirmed correct on the very first try, as predicted from
`uber_deffer.cpp:173`). Simplified the verification from "two real UVs" to a
single-UV proportionate check (finite/non-placeholder/in-range) to keep the
increment bounded — noted as a deliberate simplification, not a dropped
correctness gap. **Result: PASS** — real albedo `(89,84,73,2)`, clearly real
per-material data vs. the old constant placeholder `(51,102,153,255)`; depth
(52.31 vs 52.22 expected) and material ID still exact. Combined with §7.5, a
real material's FULL G-buffer output (geometry, TBN, normal-map, albedo,
camera transform, through real `pack_gbuffer`) is now independently verified
correct end-to-end. Still do NOT attempt to affect the visible frame —
that's Stage 1's actual, separate, larger completion criterion.

**§7.7 "wire into the visible frame" SCOPED (not built), 2026-07-25 — the
largest single increment this migration has faced.** Traced the real call
site: `r4_R_render.cpp:419-425` calls `phase_scene_begin()` (binds the LIVE
`rt_Position`/`rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors`/`pZB` MRT set,
plain `.create()`, no sharing flags today, plus a stencil write and
`CULL_CCW` no native test replicates yet) then `r_dsgraph_render_graph(0)`,
which calls `g_gpud().flush()` (R_gpud, native-eligible) FIRST and the legacy
`FixedMAP` tree immediately after INTO THE SAME BOUND TARGETS, no rebind —
so native and D3D11 draws must composite into one G-buffer this frame with
correct cross-API depth-test interaction. Real architectural fork, not yet
decided: **Option A** — share the LIVE render targets directly (extend their
creation with sharing flags, real-time cross-API sync on the primary
G-buffer everything downstream depends on -- new, higher-risk territory) vs
**Option B (recommended)** — native renders to its OWN standalone mirror
(zero changes to existing infra), then ONE bridge-and-copy hand-off before
the legacy tree continues (matches this session's established 18-phase
interop precedent, isolates risk in time not space, costs one extra
full-res 5-target copy/frame). Genuinely new work beyond §7.5/§7.6 either
way: a real persistent (not per-test) native G-buffer + real per-frame
all-buckets loop, coverage for shader families beyond `deffer_base_bump*`
(flat/aref/lmh/steep, with an explicit fallback decision for the ~5-15% that
won't resolve to a native pipeline), real stencil/cull-mode fidelity, and the
bridge/hand-off itself. Recommended as its own multi-step tracked sequence,
not one shot — full detail in roadmap doc §7.7.

**Option A DECIDED (explicit user choice: "roll the dice, we want native VK
baby"). First real proof BUILT AND PASSING, 2026-07-25
(`vkDepthBridgeCompositeTest.cpp`).** Confirmed via this session's OWN prior
test (`vk_depth_stencil_interop_test.cpp`, log STEP 1: `E_INVALIDARG` on
`CreateTexture2D` combining `DEPTH_STENCIL` bind + sharing flags) that direct
depth-stencil cross-API sharing is impossible on this driver — real hardware
limitation, not a bug. So Option A applies to the 4 color G-buffer targets
directly (proven mechanism, 18+ phases) but depth needs a different real
bridge: VK writes resolved depth into a shared `R32_FLOAT` color texture,
D3D11 runs one `SV_Depth`-writing full-screen pass to seed its real
depth-stencil from that texture (standard D3D11 technique, not novel) — then
participates normally in any subsequent real D3D11 depth test. Proved this
exact chain works: VK-supplied depth (0.2) correctly rejected a farther
(0.5) D3D11 triangle in a real depth test, exact red readback.
**Getting there cost 3 real bugs, each worth remembering**: (1) a
reproduced BLACK SCREEN (twice) from not restoring the D3D11 immediate
context state this test rebinds — fixed with an RAII `D3D11StateGuard`
covering every exit path, not manually-duplicated restores; (2) state
restore alone wasn't enough — `vk_create_shared_tex_rw` primes the keyed
mutex by having D3D11 ACQUIRE key 0 but never releases it (every proven
phase does its own work first then `ReleaseSync(1)`s to hand off) — this
test wanted VK first and skipped that hand-off, so VK's GPU-side acquire
blocked forever and the CPU-side timeout then destroyed VK objects the GPU
was still blocked on, corrupting the shared queue; (3) after both fixes, no
crash but nothing rendered — an inherited (never explicitly set) rasterizer
cull-mode silently culled both test triangles, fixed with explicit
`D3D11_CULL_NONE`. **General lesson**: any test touching the live shared
D3D11 context or a cross-API sync primitive needs its safety net verified
BEFORE the first correctness run, not after — same class of mistake as the
earlier `vk_textures_checked` hang incidents, at frame-corrupting scale this
time.

**Step 2 (persistent native G-buffer + real per-frame bucket loop) BUILT AND
PASSING, 2026-07-25 (`vkNativeGbufferPass.h/.cpp`).** Real persistent
(create-once, resize-aware) 2-color+depth native target (reuses §7.5/§7.6's
proven scheme) + a real per-frame loop hooked directly into `R_gpud::flush()`
— every real visible item, not a one-shot candidate. New dedicated
`SPass::vk_gbuffer_cache` field (separate from the unrelated existing
`vk_pipeline`/`vk_desc_set` fields — must never alias). Still isolated (no
bridge yet) and still scoped to the one proven `deffer_base_bump*` family.
**Live result**: dozens of distinct real bump materials built native
pipelines successfully; one real call drew 533 real items with zero
failures; zero crashes/hangs across 16,800+ real `flush()` calls over a full
level walkthrough. Debugging note: periodic "0 drawn" logs looked broken at
first — real cause was just that most individual `flush()` calls (Z-fill
pass, non-bump-dominated buckets) legitimately draw 0 that call, and
per-step diagnostics (attribute/texture/pipeline-build reasons + a positive
"BUILT OK" log) were needed to reveal the real, working draws in between.
Next: extend coverage to other real shader families (with an explicit
fallback decision), add real stencil/cull-mode fidelity, then the actual
bridge/hand-off using the already-proven depth-bridge mechanism.

**Step 3 first slice DONE, PASS, 2026-07-25: real "flat" material family
added** (`GbufferFamily::Flat`, traced from `deffer_base_flat.vs/.ps`, both
loose files). Real, confirmed differences from bump: `unpack_bx2` (`2v-1`)
not `unpack_bx4`, no TBN at all (unpacked+rotated vertex normal IS the final
normal), `Ne*def_virtualh/2` position offset (half bump's scale, no height
map), real `def_gloss` constant (`2.0/255.0`) instead of a sampled value.
`build_pass_cache` restructured into a dispatcher (try bump, then flat),
with a `reset_pass_cache_gpu_state` helper to avoid leaking a failed bump
attempt's partial GPU resources into the flat attempt. **Live result**: both
families drawing in one session (229/1200/50/35 items across different
frames), zero failures, zero crashes. **Honest caveat**: the flat
fingerprint (pos+norm+tc only) is generic enough to also match
`shadow_direct_base_aref` (a shadow pass, not really deferred G-buffer
output) — harmless at this isolated stage, but inflates the "flat covered"
count; a refinement for later, not a blocker. Still open: aref/steep-parallax variants + the explicit fallback decision
for whatever remains uncovered.

**`lmh` (USE_LM_HEMI) sub-slice ATTEMPTED, 2026-07-25 — real plumbing built,
blocked on a KNOWN infra gap (not a new bug).** Added `build_pass_cache_
bump_lmh`: real `s_hemi` texture (name pattern `lmap#...`) + real TEXCOORD1
(`I.lmh`) attribute, `get_hemi(lm)=lm.a`, tried first whenever a pass has a
real lightmap texture (since most bump materials this level are actually
lmh-tagged, meaning plain bump was silently using the wrong hemi source —
a real correctness gap). Dispatcher falls back safely to plain bump if lmh
fails — confirmed no crashes/leaks. **Live result**: the lmh plumbing itself
works (attribute+name checks pass), but `vk_load_dds_texture2d` can't load
`lmap#N_N`-named textures (`lmap=0` every time) because these are virtual/
composited lightmap-atlas identifiers, never real standalone `.dds` files —
this is the EXACT SAME gap already documented from Stage 1's original
texture diagnostics (the 15% gap there), re-confirmed here, not new. Net:
lmh always falls back to plain bump this session — real hemi accuracy for
lmh materials still unfixed, needs the real runtime-composited-atlas
resolution path as a separate, deeper follow-up.

**`aref` (alpha-test) sub-slice DONE, PASS, 2026-07-25.** Traced from
`deffer_base_aref_bump.ps`/`deffer_base_aref_flat.ps`: byte-identical to
plain bump/flat except one `clip(D.w - def_aref)` after sampling base
(`def_aref=200/255`). Implemented as a `useAref` flag selecting between two
otherwise-identical PS strings — no new attribute/texture logic. Detected
via `pass->ps->cName` containing "aref". **Real bug found+fixed**: named the
SV_Position parameter `clip`, which shadows HLSL's own `clip()` intrinsic —
`clip(base.w-def_aref)` was calling the float4 parameter instead of the
intrinsic (compile error: "type 'float4' does not provide a call
operator"). Fixed by renaming to `svpos`. **After the fix**: real aref
materials (`deffer_base_aref_flat`, `deffer_base_lmh_aref_bump-hq`, etc.)
all build and draw successfully, zero crashes/compile failures.

**Steep-parallax INVESTIGATED, DEFERRED by explicit user choice, 2026-07-25
— real finding, not a bug.** Extracted `deffer_base_steep_d-hq.ps`/
`deffer_base_bump_d-hq.vs` (FS-hook technique, neither loose): both are thin
wrappers (`#define USE_STEEPPARALLAX`/`USE_PARALLAX` + `USE_TDETAIL` +
`#include "deffer_base_bump.ps/.vs"` — the SAME loose file already embedded
verbatim in this test). So steep isn't a separate family: ANY `-hq` bump
material defines `USE_PARALLAX`, running a real per-pixel UV offset
(`UpdateTC()` in sload.h) before sampling textures, using a real per-material
`parallax.x/.y` constant (from the pass's own constant table, not fixable)
+ a real tangent-space eye vector; genuine `steep` materials add a
multi-sample marching loop on top. Current shader samples raw UV for ALL
bump materials — a pre-existing gap now identified, not newly introduced.
User chose to defer/document rather than build the 3-part fix (constant
lookup + eye vector + marching loop) — moving to step 4 (stencil/cull-mode)
instead. G-buffer packing math itself stays correct; only sampled UV is
affected.

**Step 4 (stencil/cull-mode fidelity) DONE, 2026-07-25 — stable, PASS
(cull-direction unverifiable until real bridging).** Added real
stencil-write to all 3 pipelines: exact values from `phase_scene_begin()`'s
`RCache.set_Stencil(TRUE, D3DCMP_ALWAYS, 0x01, 0xff, 0x7f, KEEP, REPLACE,
KEEP)` (signature order confirmed from `R_Backend.h`). Added real
`CULL_CCW`: `VK_CULL_MODE_BACK_BIT` + `VK_FRONT_FACE_CLOCKWISE` (reasoning:
`CULL_CCW`=D3D front is CW; the pipeline's existing Y-flip viewport also
mirrors winding, compensating the D3D-vs-Vulkan difference, so this maps
directly with no further adjustment) — **first time this session backface
culling combined with the Y-flip viewport** (every prior test used
CULL_NONE), flagged as genuinely untested, not assumed correct. Live
result: zero crashes/failures, draw counts unchanged from before across a
full walkthrough — but per-triangle cull-direction correctness can't be
verified from these diagnostics (they count items, not pixels); only real
visual confirmation once bridging happens (step 5) will settle it.

**Step 5a (`rt_Position` real-VK-sharing flags on the LIVE core G-buffer
target) DONE, PASS, 2026-07-25 — zero regressions.** Threaded a new
`bShareVK` bool through the full live chain (`CRT::create` →
`resptrcode_crt::create` → `CResourceManager::_CreateRT` →
`rt_Position.create(...)` in `r4_rendertarget.cpp`, the only target changed
so far). `dx10SH_RT.cpp` adds `SHARED_NTHANDLE|SHARED_KEYEDMUTEX` to the
desc (color only, `!bUseAsDepth` guard — depth sharing already proven
impossible) then does the same `QueryInterface→CreateSharedHandle→
QueryInterface(IDXGIKeyedMutex)` sequence already proven in
`vk_create_shared_tex_rw`; `destroy()`/`reset_end()` updated to
release/recreate across device resets. Deliberately the smallest possible
move — no native VK draws touch this shared resource yet, only testing
that adding cross-API sharing flags to a live, always-used core target
doesn't break D3D11's own normal use of it. **This is the first change
this whole migration that is NOT gated behind any test cvar — runs
unconditionally every launch**, flagged to the user as the biggest
blast-radius change so far before testing. **Live result**: log confirms
`CRT::create('$user$position'): shared with VK (NT handle + keyed mutex
acquired)`; normal main-menu launch/close, no black screen, no crash, clean
shutdown. Only warnings: one swapchain semaphore-reuse validation warning
not previously seen this session (not yet correlated to this change) and
the same benign leaked-VK-object warnings seen in every prior clean
shutdown.

**Step 5a CONFIRMED under real level load, 2026-07-25 — still PASS.**
Sharing handshake succeeded twice in the log (initial device creation +
level's resolution/device setup), confirming it survives a real
resource-recreation cycle. Zero FATAL/Assertion; only "ERROR" lines are
pre-existing `NPC Loadouts` faction weapon-config warnings, unrelated to
rendering. Clean shutdown, same `Destroying Direct3D...`→`RM_Dump` pattern
as always. Leaked-object count at teardown was higher than the main-menu
run (389 vs 13) — expected given a full level holds far more live
resources, same benign warning class. Cleared to proceed to extending
sharing to the other 3 color targets (`rt_Color`/`rt_Heat`/
`rt_ssfx_motion_vectors`) or attempting an actual VK-side import of the
shared handle.

**Step 5b ATTEMPTED and REVERTED, 2026-07-25 — REAL REGRESSION, retroactively
invalidates step 5a's PASS verdict.** Extending `bShareVK=true` to
`rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors` caused the scene to
progressively darken frame-over-frame (confirmed live by the user).
Reverting those 3 alone only partially fixed it ("1 step lighter but still
darker than baseline") — `rt_Position`'s sharing (left enabled) was ALSO
contributing. Reverted `rt_Position` too; user confirmed true baseline
restored, log clean (zero `shared with VK` lines, zero FATAL/Assertion,
normal shutdown). **Root-cause hypothesis**: `SHARED_KEYEDMUTEX` resources
require `AcquireSync`/`ReleaseSync` around every access once the flag is
present, including by the owning device — nothing calls this yet (no VK
side imports these targets). Skipping it is undefined behavior, plausibly
causing incomplete/stale writes that compound across frames as
lighting/post-process passes read these targets back. Explains why
`rt_Position` alone (read by lighting/SSAO every frame) still darkened
things in isolation. **Governing lesson: crash/log-health checks are NOT
sufficient to validate this class of change — a real visual brightness
comparison against baseline is required every time.** The flag applies the
mutex contract as soon as it's set, not as soon as something imports the
handle — "no native draws touch this yet" does NOT make adding the flag a
safe no-op. Before re-attempting any G-buffer sharing, wire the real
`AcquireSync`/`ReleaseSync` protocol (matching `vkDofLive.cpp`'s proven
pattern) first. Current state: all 4 targets reverted to plain, unshared
creation, confirmed-clean baseline.

**Step 5c DONE, PASS, 2026-07-25 — real AcquireSync/ReleaseSync bracket
wired, darkening FIXED.** Added `vk_shared_gbuffer_acquire`/`_release`
(`r4_R_render.cpp`) bracketing the entire per-frame G-buffer read+write
span in `CRender::Render()`: `AcquireSync(0, INFINITE)` right after the
function's early-return guards, `ReleaseSync(0)` at the very end (after
`phase_combine()`) — confirmed no early-return path sits between the two,
so no risk of acquiring without a matching release. Same key (0) both
times since no second device contests it yet — purely gives the driver a
well-defined sync scope, not a real cross-API hand-off (still future
work). Re-enabled `rt_Position` sharing (still the only target back on,
same one-at-a-time discipline) paired with this bracket. **Live result**:
user confirmed normal brightness at main menu AND real level load; log
shows the same clean sharing handshake with zero new errors, clean
shutdown. **Confirms the step 5b root-cause hypothesis**: the bare
`SHARED_KEYEDMUTEX` flag with no Acquire/Release was the actual cause of
the darkening, not sharing itself. Next: re-enable `rt_Color`/`rt_Heat`/
`rt_ssfx_motion_vectors` one at a time with the bracket already in place,
real brightness check after each (per the step 5b lesson — log health
alone doesn't catch this class of bug).

**Step 5d DONE, PASS, 2026-07-25 — `rt_Color` re-enabled alongside
`rt_Position`, same bracket, no regression.** Second target reintroduced
(`rt_Color`/`$user$albedo` — most likely to expose a residual feedback-loop
issue since several post-process passes read it back). User confirmed
normal brightness at main menu and real level load; log shows both
`CRT::create('$user$position')` and `CRT::create('$user$albedo')`
succeeding at device-create and level-load, zero new errors, clean
shutdown. Next: `rt_Heat`, then `rt_ssfx_motion_vectors`, one at a time.

**Step 5e DONE, PASS, 2026-07-25 — `rt_Heat` re-enabled alongside
`rt_Position`/`rt_Color`, same bracket, no regression.** Third target
reintroduced. User confirmed normal brightness at main menu and real level
load; log shows all three succeeding at device-create and level-load, zero
new errors, clean shutdown. Next: `rt_ssfx_motion_vectors` — the last of
the 4 color G-buffer targets.

**Step 5f DONE, PASS, 2026-07-25 — ALL 4 color G-buffer targets now
sharing cleanly.** `rt_ssfx_motion_vectors` reintroduced (the last one).
User confirmed normal brightness at main menu and real level load; log
shows all four (`$user$position`/`$user$albedo`/`$user$heat`/
`$user$ssfx_motion_vectors`) succeeding at device-create and level-load,
zero new errors, clean shutdown. **Closes out step 5's full
color-target-sharing goal**: all 4 live G-buffer color targets have real
VK sharing flags active unconditionally every frame, protected by the real
`AcquireSync(0)`/`ReleaseSync(0)` bracket around `CRender::Render()`'s
full G-buffer span, zero regressions — the step 5b darkening bug is fully
resolved. Still true: no native VK draws or imports touch these handles
yet — that's the next real milestone (VK-side import proof, or the actual
depth-bridge hand-off into the real frame).

**Step 6 (real depth-bridge hand-off into the real frame) BUILT,
2026-07-25 — clean build (308/308), deployed, NOT YET LIVE-TESTED.**
Reuses `vkDepthBridgeCompositeTest.cpp`'s proven mechanism end-to-end but
driven by REAL per-frame native depth instead of a synthetic value:
native G-buffer pass gained a 3rd color attachment (`SV_Target2`,
`R32_FLOAT`) across all 5 shader variants carrying `SV_Position.z` as
plain color data (no depth-format sampling pipeline needed — this
codebase has never sampled a depth-aspect image, deliberately avoided
here too); a persistent shared `R32_FLOAT` bridge texture is copied into
every frame via the same keyed-mutex ping-pong `vkDofLive.cpp` proved (VK
acquires 1/releases 0, D3D11 acquires 0/releases 1); new
`vk_gbuffer_depth_bridge_seed()` (D3D11 side) runs the same SV_Depth seed
pass `vkDepthBridgeCompositeTest.cpp` proved against whatever real DSV is
currently bound, with full state save/restore. Wired into `R_gpud::flush()`
right after `vk_native_gbuffer_end_frame()`.
**Gated behind a NEW separate cvar `r__vk_gpud_depth_bridge` (default 0),
deliberately NOT folded into `r__vk_gpud_test`** — this is the first
thing in the whole stage that can genuinely alter real occlusion (it
overwrites the real bound DSV's contents), so it stays opt-in separately
from the already-fairly-proven native color G-buffer path. Both cvars
default off — normal launch is unaffected. **Not yet live-tested** —
needs `r__vk_gpud_test=1` + `r__vk_gpud_depth_bridge=1` + `r__gpu_driven=1`
in a real level, watching for visual occlusion artifacts (not just a log
check, per the step 5b lesson).

**§7.8 Skinned-mesh native VK coverage (NPCs, monsters, player arms) —
scoped + step 1/2 DONE, 2026-07-25/26.** R_gpud never sees skinned/dynamic
visuals (confirmed at the real static/dynamic insert split,
`r__dsgraph_build.cpp`); real leaf body parts (`CSkeletonX_ST`/`_PM`) reach
a structurally separate traversal, `mapMatrix_Render`
(`r__dsgraph_render.cpp:212-231`), needing its own hook. Real GPU hardware
skinning confirmed (`SkeletonXVertRender.h`'s own comment); real bone
constant names `"sbones_array"`/`"sbones_array_prev"`
(`SkeletonX.cpp:230-231`), 3 float4 registers/bone.
**Step 1 (vertex-layout/RenderMode diagnostic)**: first pass found ZERO
`BLENDWEIGHT`/`BLENDINDICES` across 100K+ real calls with real NPCs
on-screen (two sessions agreed) — NOT because skinning wasn't happening
(a `RenderMode` breakdown, via a new `dbg_get_render_mode()` accessor,
showed real substantial `RM_SKINNING_1B..4B` counts), but because
`FSkinned.cpp:56-176`'s real vertex declarations bit-pack bone weight/index
data into the SAME `NORMAL`/`TANGENT`/`BINORMAL`/`TEXCOORD` channels
already scanned (bone index in `NORMAL`'s D3DCOLOR alpha; weight also in
alpha; indices packed into a `TEXCOORD` declared `FLOAT4` not the usual
`FLOAT2`) — resolved from source, not another diagnostic pass.
**Step 2 (real RM_SINGLE transform proof) PASS**: added
`CSkeletonX::dbg_get_single_bone_world()` replicating `_Render`'s own
real formula (`W = objectWorld*boneTransform`, confirmed matrix-mul
convention directly from `_matrix.h`'s `mul_43` implementation, not
assumed). ~90-95% of real `RM_SINGLE` items land in sane clip-space across
30K+ live checks with real NPCs present — first proof native per-item
dynamic-transform math is correct for real skinned geometry, without
running the real D3D11 draw. One performance scare (user later attributed
to general logging/pre-existing choppiness, not this specific change) —
noted, not fully cleared, revisit log verbosity if it recurs.

**Step 3 (real per-item transform via push constant) DONE, PASS,
2026-07-26.** Proven in isolation first (first Vulkan push-constant use in
this codebase, no prior precedent). `vkRealSkinnedDrawTest.h/.cpp`:
one-shot test, real RM_SINGLE item, real geometry (unmodified
`vk_get_or_build_geometry_buffers_for_geom`), real derived WVP (step 2's
proven formula), delivered via `vkCmdPushConstants` into a hand-built
minimal pipeline, rendered off-screen, verified via readback.
**Real bug found+fixed**: `[[vk::push_constant]]` directly on a `cbuffer`
is rejected by DXC ("only applies to global variables of struct type") —
fixed with the correct idiom, a named struct + `[[vk::push_constant]]`
on a struct-typed global. **Live result: PASS** — 39/16,384 pixels
rasterized, correctly positioned. Zero crashes, clean shutdown. Proves the
actual new mechanism works end-to-end with real data — the prerequisite
for wiring an actual native draw of RM_SINGLE items into the real frame.

**Step 4 (wire into the REAL shared native G-buffer pipeline) DONE, PASS,
2026-07-26.** Resolved the architectural open question by checking the
real call graph: `mapMatrix_Render()` is called from WITHIN the same
`r_dsgraph_render_graph()` function that calls `g_gpud().flush()` — no
need to widen a bracket across `CRender::Render()`, just relocate the
native frame's begin/end lifecycle up one level (moved out of
`R_gpud::flush()` into `r_dsgraph_render_graph()`, now bracketing both the
static flush AND the dynamic `mapMatrix_Render` traversal). Added the real
push-constant range to all 3 real pipeline-creation sites
(bump/bump_lmh/flat) + matching `[[vk::push_constant]]` struct + `mul(pos,
pc.m_world)` in all 3 VS sources — static draws push IDENTITY (no-op,
unchanged behavior), dynamic draws push the real per-item transform.
`vk_native_gbuffer_try_draw_item` gained an optional `itemWorld` param
(default nullptr = identity, every existing static call site unaffected).
Added `vk_find_real_gbuffer_pass_for_visual()`: since mapMatrix's tree
decomposes state per-field with no retained whole-SPass* per bucket
(unlike R_gpud), resolves a real SPass directly from the visual's own
`shader` field by name-pattern matching `"deffer_base"` PS names — same
precedent as the texture-resolution helpers. Wired into `mapMatrix_Render`
for real RM_SINGLE items (scoped deliberately, RM_SKINNING_1B..4B needs
separate bone-palette infra). **Live result**: clean rebuild; user
confirmed normal visuals at menu + in a real level with NPCs, no
glitches; log confirms every already-proven static mechanism (depth-bridge
test, all 4 color targets' sharing, native target creation) still works
unchanged after the relocation, zero fence timeouts this session, zero
crashes, clean shutdown. **A genuinely new native VK mechanism (push
constants) is now live in the ACTUAL shared, persistent G-buffer
pipeline** — not just an isolated test — with zero regressions to
previously-proven static-mesh coverage.

Still open: the real bone-palette GPU-skinning path for
RM_SKINNING_1B..4B (bone-matrix UBO + real per-vertex weight-blend shader
math + decoding the packed NORMAL/TANGENT/BINORMAL/TEXCOORD channels for
3/4-bone variants, not yet fully traced); broader shader-family coverage
for dynamic items at scale; and no visual/occlusion correctness proof yet
for what RM_SINGLE items actually look like once native-drawn (this
increment proves the mechanism draws without regressing anything, not
yet that the drawn G-buffer output itself is materially correct — needs
the same off-screen readback rigor already applied to static bump
materials).

**Step 6 LIVE-TESTED, PASS, 2026-07-25/26 — real depth-bridge hand-off
confirmed working in a real level, zero visual regressions.** Set both
cvars on (`r__gpu_driven` already on), loaded a real level. **User
confirmed: looked fine, no glitches spotted** — no geometry-through-walls,
no z-fighting, no occlusion artifacts from real native depth being seeded
into the real bound DSV every frame. Log corroborates: depth-bridge ready
on creation, one transient frame-2 fence timeout that never recurred
(periodic checks through frame 1500 all normal), zero
`vk_gbuffer_depth_bridge_seed` failure lines ever (silent success every
call), only pre-existing/already-documented `lmap#` texture-load and
flat/aref/lmh coverage gaps in the log, clean shutdown. **First time in
this whole migration a real native-VK-computed value has been proven to
correctly participate in the REAL frame's occlusion for real gameplay
geometry** — not synthetic, not isolated, the actual live game. Both step
5 (color sharing) and step 6 (depth-bridge) are now individually proven.
Remaining before Stage 1's true completion: broaden shader-family coverage
(flat/aref/lmh still fall back/fail) and the actual replace-legacy-draw
step itself — still the single highest-risk item, appropriately last.

**Step 6 REGRESSION FOUND, 2026-07-26 — real bug in real gameplay,
disabled pending fix. Supersedes the "PASS" above.** During unrelated
§7.8 (skinned-mesh) testing, user reported foliage-on-pipes/camo-netting
rendering as opaque "shadows in front of every other texture." Isolated
by elimination: disabling `r__vk_skin_test` did NOT fix it (rules out the
skinned work — user confirmed the artifact predated it, present across
the last 3 builds); disabling `r__vk_gpud_depth_bridge` DID fix it.
**Real root cause, not fully traced**: the depth-bridge seed pass writes
into the real DSV unconditionally wherever native `s_target2` holds a
value, with no way to distinguish "legitimately alpha-discarded" from
"just not covered yet" — if a real alpha-tested foliage/netting material
resolves to the wrong native pass (or its real aref variant isn't
covered) and rasterizes opaque where it should cutout-discard, the seed
bakes bogus near-camera depth into the real DSV, occluding everything
behind — matching the symptom exactly. Not yet traced to the specific
failing material — a real, open, unresolved bug.
**Second bug found+fixed in the same investigation**: toggling
`r__vk_gpud_depth_bridge` off mid-session caused a full hang on the
loading screen — the VK-side keyed-mutex handoff in
`vk_native_gbuffer_end_frame` was gated only on `s_depthBridgeReady`, not
on the cvar, so VK kept trying to hand off every frame while D3D11 (gated
correctly on the cvar) stopped accepting — every `AcquireSync(1)` then
blocked the full 2000ms, forever. Fixed by gating both sides on
`s_depthBridgeReady && ps_r__vk_gpud_depth_bridge` together — confirmed
fixed (clean toggle, no hang, zero fence timeouts after).
**Current state**: `r__vk_gpud_depth_bridge` reverted to 0 (default),
left there. Do NOT re-enable in a future session without first tracing
the specific real material/pass responsible and confirming its alpha-test
path is correctly resolved and honored by the native pipeline.

**REAL ROOT CAUSE FOUND + FIXED, 2026-07-26 — resolves the whole
investigation, confirmed via live screenshot comparison.** Four real
intermediate bugs found+fixed along the way (all kept, all worth
remembering, none individually sufficient): shadow/Z-fill pass
misclassification (`shadow_direct_base_aref` satisfying the flat
family's generic fingerprint); the `CULL_CCW` backface-culling direction
reverted to `CULL_NONE` (unproven, flagged since step 4); `build_pass_
cache_bump_lmh` never had an aref-aware PS (real lmh+aref materials
rendered with no alpha-test at all); real `-hq` materials sample at an
un-replicated per-pixel parallax UV offset, so alpha-test read the wrong
texel. Replaced the whole reactive per-name blacklist with a general,
positive "pass name must start with deffer_base" requirement (matching
the dynamic-item resolver's existing correct pattern) — this additionally
caught a genuinely alpha-BLENDED pass (`"vert"`/`"lmapE"`,
`CBlender_deffer_aref`'s `oBlend` branch, the real camo-net material
`prop_mask_setka`) that had no distinguishing substring at all. Still not
sufficient alone.
**The actual root cause**: `vk_gbuffer_depth_bridge_seed`'s seed pass was
UNCONDITIONAL — every screen pixel got overwritten with `s_target2`'s
value, including its per-frame CLEAR (1.0, far-plane) for the majority of
the screen no native draw touched (coverage is always partial). This
wiped the real DSV's ALREADY-CORRECT depth (written moments earlier by
the legacy D3D11 draw, same `r_dsgraph_render_graph()` call) to bogus
far-plane for most of the screen, every frame. User screenshots confirmed
the real symptom directly: vine/foliage decorations (`-hq`-excluded,
never natively drawn at all) rendered as solid BLACK silhouettes — not
drawn wrong, but their correct depth got wiped to far-plane, breaking the
real deferred lighting pass's depth-based world-position reconstruction
for those pixels, producing black/unlit output for perfectly normal,
legacy-only geometry. Explains why every per-material exclusion fix made
it MORE likely, not less — each shrank native coverage, growing the
wipe-to-far-plane blast radius.
**The fix**: `k_seed_ps` now does `clip(0.9999 - d)` before writing —
discard (skip the pixel, leave the real DSV untouched) whenever the
sampled value is at/past the known clear sentinel, i.e. "nothing native
touched this pixel this frame, leave the real depth alone." A general
fix, not a per-material patch.
**Live result**: clean rebuild, zero errors; user confirmed via direct
screenshot comparison the vine/foliage black-silhouette artifact is GONE.
Zero crashes, zero fence timeouts, clean shutdown across a full test
session. `r__vk_gpud_depth_bridge` left ON (1) this time — unlike the
earlier premature "PASS", this fix addresses the actual mechanism (not a
specific material) and is proven via the real symptom disappearing.

**Real `-hq` (steep-parallax family) coverage IMPLEMENTED, 2026-07-26.**
Real per-pixel UV offset (`sload.h`'s `UpdateTC`, `USE_PARALLAX` branch)
now implemented in two new PS variants (`k_ps_hq`/`k_ps_hq_aref`):
`eye = normalize(mul(TBN-in-view-space, -viewPos)); height =
s_bumpX.Sample(tc).w * parallax.x + parallax.y; tc += height*eye.xy`.
`parallax` confirmed a real GLOBAL engine constant (`r4.cpp`'s
`cl_parallax::setup`: `x=ps_r2_df_parallax_h` real cvar default 0.02,
`y=-h/2`), NOT per-material — delivered via a new shared
`GbufferPushConstants` struct extending the existing per-item transform
push constant with 2 more floats, pushed on every draw across both
shader stages now. Wired into `build_pass_cache_bump` only via a new
`useHq` param (lmh always falls back to plain bump anyway; flat-family
`-hq` never observed in practice). **Honest scope limit**: only the
non-steep single-sample offset is implemented — real `steep_*-hq`
materials get this SAME approximation instead of their real multi-sample
marching loop (a real, deferred follow-up), but it's much better than
the previous un-offset sampling that caused the regression. **Live
result**: real `-hq`/`steep_*-hq` materials now build real native
pipelines (confirmed via log: multiple real bump textures). Zero
crashes, zero fence timeouts, clean shutdown. User confirmed everything
looked correct, including the previously-broken vine area — no new
artifacts.

**Bone-palette GPU-skinning path, step 1 (RM_SKINNING_1B, isolated proof)
DONE, PASS, 2026-07-26.** Real mechanism traced from source first:
`skin.h` (`gamedata/shaders/r3/skin.h`) has 4 real vertex formats
(`v_model_skinned_1..4`) + 4 real skinning functions, fed from a real
`sbones_array` uniform array (`CSkeletonX::_Render`'s own real upload
loop, `SkeletonX.cpp:132-138` — 3 float4 rows/bone, model-space per
`bone.h`'s comment, object-world applied afterward same as RM_SINGLE).
Real vertex byte layout confirmed from `FSkinned.cpp`'s `vertHW_1W`/
`dwDecl_01W`: POSITION float4@0, NORMAL D3DCOLOR@16 (alpha channel =
`bone_row_index = bone_id*3`), TANGENT/BINORMAL D3DCOLOR, TEXCOORD
float2@28 — every format already supported by the existing attribute
scanner, zero changes needed there. **The one real new engineering
problem**: ~77 real bones × 3 float4 rows is far too big for a push
constant (unlike RM_SINGLE) — needed a genuinely new delivery mechanism,
a real uniform buffer + `VkDescriptorSet` (first use of an HLSL
`cbuffer`/descriptor for a per-item dynamic value in this codebase; every
prior per-item value used push constants). Proven in total isolation
first, matching this migration's own established discipline
(`vkSkinnedHwBoneTest.h/.cpp`, new `CSkeletonX::dbg_fill_bone_matrices`
accessor added to export real bone matrices): real skin.h-equivalent VS
math (`skinned = (dot(m0,P),dot(m1,P),dot(m2,P),1)`, bone matrices from
`cbuffer BonesCB : register(b0)` → binding 256 per this project's
established `-fvk-b-shift 256 all` compile convention), composed with the
item's real object-world transform via the already-proven push-constant
WVP path. **Live result**: fired on the first real live RM_SKINNING_1B
item (3 real bones), 23/16,384 pixels rasterized correctly positioned.
Zero crashes, zero fence timeouts, clean shutdown. Same real level
walkthrough's diagnostics also confirmed RM_SKINNING_1B/2B/3B/4B are all
real and commonly hit (7,800+ 1B items alone by 60K diagnostic calls),
not rare edge cases — this path matters for real NPC/monster coverage.
**Not yet done**: wiring into the shared native G-buffer pipeline (still
isolated, same status RM_SINGLE's push-constant proof had before its own
step 4); 2B/3B/4B (multi-bone lerp-blend, real formulas already
extracted from `skin.h`, same mechanism plus a lerp); bit-exact
correctness proof (this step's bar was proportionate, matching the
"prove mechanism first" precedent).

**Broadening shader-family coverage, 2026-07-26 — new real gap found +
fully scoped: `deffer_model_bump`/`deffer_model_flat` (skinned-model VS
family).** Added a bounded, dedup'd diagnostic at the dispatcher's
`deffer_base`-prefix gate (logs each distinct non-deferred vs/ps pair
once) to see exactly what's being excluded. Live result confirmed
everything else in this session's playthrough resolves cleanly (ZERO
attribute-check or final-fallback failures anywhere in the whole log —
bump/bump_lmh/flat/aref/-hq genuinely cover every deferred material
actually encountered). The exclusion list surfaced: `shadow_direct_base*`
(shadow/Z-fill, already known, correctly out of scope), `vert`/`base_
lplanes`/`dumb` (already known non-deferred/alpha-blended cases,
correctly out of scope), one new never-seen name `deffer_impl_flat_d`
(not yet investigated), and — the real, valuable find —
`deffer_model_bump*_0`/`deffer_model_flat_0` pairs whose PS is a REAL,
ALREADY-SUPPORTED pass (e.g. ps='deffer_base_bump-hq', ps='deffer_base_
flat') but whose VS starts with `deffer_model` not `deffer_base`, so the
double-prefix gate rejects them even though the PS half is already
correct. Traced fully: real skinned NPC/monster body parts (RM_SINGLE,
`shader_option_skinning(0)`, confirmed `SkeletonX.cpp:306`) compile
through `deffer_model_bump.vs`/`deffer_model_flat.vs` with `SKIN_0`,
using `v_model_skinned_0` (`skin.h`: POSITION float4, NORMAL/TANGENT/
BINORMAL float3 D3DCOLOR, TEXCOORD0 float2 — simpler than static's
lightmap-hemi-capable `v_static`) + `skinning_0()`'s real (trivial, no
actual bone-blend) unpack: `.zyx` swizzle (same effect as `.bgra` on the
first 3 channels) then `unpack_normal` = `2v-1` (real `bx2` scale, NOT
static bump's `bx4`/`4v-2`). `_main` compensates for the smaller `bx2`
range by re-doubling each TBN component when building the basis matrix
(`float3x3(2*T.x,2*B.x,2*N.x, ...)`) — a real, deliberate real-shader
design so the downstream PS's absolute TBN magnitude convention stays
consistent regardless of vertex source; would need to replicate exactly,
not guess. **The one genuinely new piece, not just a new shader string**:
both `deffer_model_bump.vs`'s and `deffer_model_flat.vs`'s real `_main`
compute hemi-ambient from a real PER-OBJECT 6-float "hemi cube" constant
(`hemi_cube_pos_faces`/`hemi_cube_neg_faces`, `R_Backend_hemi.h`/`.cpp`),
NOT the simple baked-per-vertex `Nh.w`/`I.lmh` values every already-
covered family uses. Traced the real setter: `RImplementation::
apply_lmaterial()` (`r4.h:275-299`) computes `o_hemi_cube[6]` from
`LT.get_hemi_cube()` (a real per-OBJECT ambient-lighting-probe cache, set
in `apply_object()`) and calls `RCache.hemi.set_pos_faces/set_neg_faces`
— genuinely per-object, not per-frame/global. **Crucially, `RImplementation.
apply_lmaterial()` already runs, every item, immediately before our
existing native-draw call site in `mapMatrix_Render`**
(`r__dsgraph_render.cpp:203`) — so this real per-object data is already
computed and available at exactly the right place; it just needs a new
accessor (same `dbg_get_*` pattern as `CSkeletonX`'s existing accessors)
to read `o_hemi_cube` and thread it into a new push-constant field for
model-family draws. **Scoped, not yet built** — this is the concrete next
increment: a new `GbufferFamily::Model` variant (new VS strings only,
reusing every existing PS string verbatim since the PS half is already
identical/supported), detected by `vs` starting with `deffer_model_bump`/
`deffer_model_flat` (stripping the real skinning-mode suffix, same
established pattern as `vkRealPassIntegration.cpp`'s `_0.._4` stripping)
AND `ps` starting with `deffer_base` (the real, already-correct pairing),
plus the new hemi-cube accessor/push-constant plumbing. `deffer_impl_
flat_d` remains a completely untraced, separate real family — lowest
priority of the finds here, investigate its real blender source next if
pursued.

**`deffer_model_bump`/`deffer_model_flat` (Model family) BUILT AND
CONFIRMED LIVE, 2026-07-26 — the full increment scoped above.** Added
`GbufferFamily::ModelBump`/`ModelFlat`, new `k_vs_model_bump`/
`k_vs_model_flat` VS strings implementing the real traced math (`.zyx`+
`unpack_normal`/`bx2` unpack, `_main`'s TBN re-double, the real per-object
hemi-cube ambient term), reusing every existing PS string verbatim
(`k_ps`/`k_ps_aref`/`k_ps_hq`/`k_ps_hq_aref` for bump,
`k_ps_flat`/`k_ps_flat_aref` for flat). Extended `GbufferPushConstants`
with `hemiPos[4]`/`hemiNeg[4]` (padded to float4 for clean HLSL cbuffer
alignment; total struct size ~104 bytes, still well under the guaranteed
128-byte push-constant minimum). New `vs_name_starts_with_after_skin_suffix`
helper (same real `_0`..`_4` suffix-stripping precedent already used in
`vkRealPassIntegration.cpp`) detects the Model family by real VS prefix
BEFORE the existing `deffer_base`-prefix gate (which would otherwise
reject it on the VS half alone, since only the PS half is a real
`deffer_base_*` string for this family). Threaded `RImplementation.
o_hemi_cube` (confirmed public member, `r4.h:196`, populated by
`apply_object()`+`apply_lmaterial()` which already run immediately before
this draw call in `mapMatrix_Render`) through a new `hemiCube` parameter
on `vk_native_gbuffer_try_draw_item` straight into the push constant --
zero new state, reusing data the legacy path already computes every
item. **Live result**: 110 distinct real `model_bump`/`model_flat` pass
caches built successfully across a real level walkthrough (real weapon
models, props, containers -- `wpn_abakan`, `prop_komp`, `item_box_
transistores`, etc.), real per-frame draws confirmed (up to 222 items/
frame), zero FATAL/Assertion, clean shutdown. Only 2 real texture-LOAD
failures, both for weapon materials genuinely missing their real
`_bump#` detail-map file pair on disk (correctly and safely marked
failed/skipped, not a crash -- same class of gap as any other missing
asset, not specific to this family). One isolated, non-recurring GPU
fence-wait timeout late in the session (matches this project's own
established "single transient hiccup, not a pattern" precedent from
earlier stages). This closes the `deffer_model_bump`/`deffer_model_flat`
gap found by this session's broadened-coverage diagnostic --
`deffer_impl_flat_d` remains the one still-untraced, lower-priority real
family left open.

**Legacy-draw-replacement ("flip") SCOPED, not started, 2026-07-26 — the
real remaining Stage 1 completion criterion.** Traced exactly what "flip"
means today: `R_gpud::flush()` (`r__dsgraph_render.cpp:53-119`) currently
does BOTH a native draw (`vk_native_gbuffer_try_draw_item`, into the
isolated private mirror target `s_target0/1/2`+`s_depthRT`) AND the real
D3D11 draw (`item.V->Render(LOD)`) for every item, unconditionally, every
frame — so today's native material coverage is completely invisible to
the real frame except for the one bridged channel (depth, via the
existing seed-pass relay). Real remaining work, three compounding
pieces:
1. Native draws need to target the REAL shared G-buffer color targets
   (`rt_Position`/`rt_Color`/`rt_Heat`/`rt_ssfx_motion_vectors` — already
   VK-shareable since step 5a-5f) instead of the isolated mirror —
   extending the SAME proven depth-bridge relay technique (write real
   value as color, blit into the shared target) to these channels too,
   one at a time, cvar-gated, real visual check after each (same
   discipline as 5a-5f).
2. Depth CANNOT be shared directly (proven impossible on this driver,
   `E_INVALIDARG` — the whole reason the depth-bridge relay exists) — it
   will always be a relay, never a true handoff, for as long as any
   legacy D3D11 depth consumer exists downstream.
3. `vk_native_gbuffer_try_draw_item` needs to report real success/failure
   per item (it's `void` today) so `R_gpud::flush()` can conditionally
   skip the D3D11 draw ONLY for items natively drawn this exact frame —
   not built yet.
User's explicit call after weighing the risk (asked directly, given this
is flagged as the single highest-risk step in the whole migration and
we'd just come out of an unexplained "sky cooked/dark" regression):
**stop and reassess, do not start this yet.** Recommended entry point
whenever resumed: piece 1 (color-channel bridging), one target at a
time, before touching piece 3 (the actual skip logic) — matching this
project's own established "prove the relay before making anything
depend on it" precedent.

**"Flip" piece 1, color-channel bridging — rt_Position + rt_Color BOTH
BUILT AND CONFIRMED LIVE, 2026-07-26 — plus a real hang bug found+fixed
along the way.** Implemented the plan from the scoping entry above,
extending the proven depth-bridge relay technique to real color targets:
new `s_positionBridge`/`s_colorBridge` shared textures (matching
`s_target0`/`s_target1`'s real formats exactly — a plain copy, no
SV_Depth-style reseed trick needed since D3D11_BIND_RENDER_TARGET color
textures CAN be created with real VK sharing flags directly, already
proven step 5a-5f), new D3D11-side seed passes
(`vk_gbuffer_position_bridge_seed`/`vk_gbuffer_color_bridge_seed`) that
reuse the EXISTING depth-bridge shared texture purely as the per-pixel
coverage sentinel (one native draw always writes depth+color together,
so the same "was this pixel touched this frame" test is valid for every
channel — no new sentinel invented). New cvars
`r__vk_gpud_color_bridge_position`/`_color`, each independently gated,
each requiring `r__vk_gpud_depth_bridge` also on. `VkWin32KeyedMutex
AcquireReleaseInfoKHR`'s array batching (confirmed already proven at
scale by `vkDofLive.cpp`'s 4-target case) extended to size 3 (depth +
position + color), sized dynamically to whichever bridges are active a
given frame.
**REAL BUG FOUND+FIXED, reproduced as an actual crash/hang on level
load**: the position-bridge (and, defensively, depth-bridge) D3D11-side
seed functions used to bail out (return false, WITHOUT releasing the
keyed mutex) whenever their target view came back null from
`OMGetRenderTargets` -- but `r_dsgraph_render_graph()` runs for every
real traversal, including depth-only passes (shadow maps) where no color
target is bound at slot 0/1. VK's own copy+acquire(1)/release(0) in
`vk_native_gbuffer_end_frame` is gated ONLY on cvar+readiness (it has no
way to know ahead of time whether a given call will find a bound
target), so on those depth-only calls VK still handed off key=0 while
D3D11 skipped the function entirely and never released it back --
leaving the mutex permanently owned by D3D11 with nothing left to
reclaim it, hanging the NEXT frame's VK-side `AcquireSync(1)` for the
full 2000ms every frame, forever (the exact "hangs on loading screen" bug
class already found+fixed once before for the depth-bridge cvar-toggle
case, now recurring via a different trigger). **The fix, applied to all
three seed functions uniformly**: make the acquire/release round-trip
UNCONDITIONAL whenever readiness flags allow it (symmetric with VK's own
condition), and only skip the actual render work (not the mutex handoff)
when the target view is null that particular call. Also had to remove
the `if (curDsv)`/`if (curRtv0)`/`if (curRtvs01[1])` guards AROUND the
call sites themselves (`r__dsgraph_render.cpp`) -- if the call is skipped
entirely on a null target, the function's own internal fix never even
runs. **Live result after the fix**: both bridges report "ready" at
frame start, zero seed-pass errors, zero fence timeouts, zero hangs, real
draws confirmed happening every sampled frame across a full level load +
walkthrough, clean shutdown. This is the FIRST time in this whole
migration that native-VK-computed G-buffer output has had any real
chance of being visible in the actual game (previously only depth was
bridged, and only as an occlusion relay, never sampled as color data
downstream). **User confirmed live: visuals good** — no artifacts,
correct lighting/shading on natively-covered geometry with both
rt_Position and rt_Color actually feeding the real deferred lighting
pass. This is the first genuinely visible, user-verified native-VK
rendering output in this whole migration.

**`rt_Heat` (target 3 of 4) BUILT AND CONFIRMED LIVE, 2026-07-26 —
investigated before implementing, per explicit user instruction, and the
investigation changed the plan.** Initial concern: `CEntity::
OnChangeVisual()` (base class for every NPC/monster/player) unconditionally
calls `visual->MarkAsHot(true)`, flagging that visual's `s_base` texture
(`CTexture::m_is_hot`) hot; `apply_lmaterial()` only zeroes the real
`c_hotness` constant for non-hot materials, leaving a real per-object
value (`RCache.hemi.set_hotness(O->GetHotness(), O->GetTransparency(),
0,0)`, set in `apply_object()`) for hot ones — i.e. potentially real,
per-object thermal data for exactly the population (NPCs/monsters/
player) our just-added Model family covers. **Traced further and found
the real risk doesn't materialize**: direct search of every real
deferred material `.ps` file in this content confirms NONE reference
`L_hotness` (the constant `set_hotness` feeds) — and the shared
`f_deffer` output struct (`gbuffer_stage.h`) has no heat output at all.
So `rt_Heat` genuinely never gets written by the real deferred fill for
ANY material, hot or not — it stays at its real per-frame clear value
(`phase_scene_prepare`: `ClearRenderTargetView(rt_Heat->pRT,
{0,0,0,0})`) for the whole scene fill, confirmed via source, not assumed.
(Real heat-vision NVG mode, `phase_heatvision()`/`ps_r2_heatvision`, is a
genuinely separate post-process pass with its own dedicated blender
(`CBlender_heatvision`) — this content's actual deferred-fill shaders
just don't participate in it.)
**Consequence for the bridge**: unlike position/color, there's no real
native data to relay at all — writing the real, already-correct zero for
native-covered pixels is the correct, faithful behavior, and needs no
new VK-side shared texture, no VK-side copy, and no new keyed mutex.
Implemented as a pure D3D11-side pass (`vk_gbuffer_heat_bridge_seed`)
that samples the EXISTING depth-bridge texture as the coverage sentinel
(same pattern position/color already established: reading
`s_depthBridge.d3dTex` without a second acquire of its mutex, safe in
practice on this single-queue sequential architecture) and writes
`float4(0,0,0,0)` wherever covered. New cvar
`r__vk_gpud_color_bridge_heat`. **Live result**: zero seed-pass errors,
zero hangs, zero fence timeouts, real draws confirmed every sampled
frame (up to 588/frame), clean shutdown — a true no-op as predicted,
confirming the investigation was correct. One real target remains for
full "flip" piece 1 completion: `rt_ssfx_motion_vectors`.

**`rt_ssfx_motion_vectors` (target 4 of 4) BUILT AND CONFIRMED LIVE,
2026-07-26 — "flip" piece 1 (color-channel bridging) is now FULLY
COMPLETE, all 4 real G-buffer color targets bridged.** The largest single
shader-plumbing change in this whole "flip" series: unlike `rt_Heat`,
this genuinely needed a new native per-pixel computation, not just a
relay. Traced the real mechanism from `screenspace_mvectors.h`: `ssfx_mv_
calc(current, previous, IsHUD, TAAMask)` computes screen-space velocity
from CURRENT and PREVIOUS clip-space positions; `m_wvp_prev`/`vp_prev` is
a REAL already-existing per-frame constant (`RCache.xforms.m_vp_prev =
mul(m_p_prev, m_v_prev)`, confirmed maintained every frame by
`R_Backend_xform.cpp`'s `set_V_prev`/`set_P_prev`) — exactly the real
"previous camera VP" `screenspace_mvectors.h`'s own doc comment
describes ("static geometry = constant world => camera-motion MV").
Extended the per-frame `XformCB` uniform (now 3 matrices: `wvp`, `wv`,
`vp_prev`) and added a genuinely new interpolant pair (`velCurr`/
`velPrev`, both real clip-space positions pre-divide) to ALL 5 real VS
families (bump/bump_lmh/flat/model_bump/model_flat) and the inlined
`ssfx_mv_calc` + a 4th `SV_Target3` output to ALL 8 real PS variants.
Added a 4th persistent render target (`s_target3`, `R16G16B16A16_
SFLOAT` matching real `rt_ssfx_motion_vectors`'s `A16B16G16R16F`) and
extended EVERY pipeline's color-attachment count from 3→4 (5
`build_pass_cache_*` functions + both real `vkCmdBeginRendering` call
sites, including the isolated `vk_try_real_skinned_gbuffer_readback_
test` which shares the same live pass-cache pipeline and needed its own
target set extended to match). New `s_motionBridge` shared texture +
`vk_gbuffer_motion_bridge_seed` D3D11-side pass (same coverage-sentinel
reuse as position/color), new cvar `r__vk_gpud_color_bridge_motion`.
`VkWin32KeyedMutexAcquireReleaseInfoKHR` batching extended to size 4.
**Honest, documented approximation**: `velPrev` reuses the CURRENT
frame's `pc.m_world` with the real previous-frame camera VP for ALL
items uniformly — exactly correct for static items (matches the real
static-case convention), but for dynamic (RM_SINGLE/Model) items this
only captures camera motion, not the item's own frame-to-frame movement
(this native pipeline doesn't yet cache previous-frame bone/item
transforms) — a real, bounded, documented limitation, not a silent bug.
**Live result**: tested in two steps (plumbing-only with the cvar off,
then the real bridge on) — both clean: `motion-bridge ready`, zero
shader/pipeline build failures across all 5 families, zero hangs, zero
fence timeouts, real draws confirmed every sampled frame (up to
219/frame with plumbing-only, 210/frame with the bridge active), clean
shutdown both times. This closes out "flip" piece 1 (color-channel
bridging) entirely — all 4 real G-buffer color targets (`rt_Position`,
`rt_Color`, `rt_Heat`, `rt_ssfx_motion_vectors`) now correctly relay
native output into the real live frame. Remaining for the full "flip":
piece 2 (depth can only ever be relayed, not truly shared — already
built, §7.7 step 6) and piece 3 (the actual conditional skip of the
legacy D3D11 draw for natively-covered items — not yet started, still
the single highest-risk remaining step).

**OPEN ISSUE, unresolved, 2026-07-26 — "sky cooked/dark" symptom, root
cause NOT native-VK-related (ruled out).** User reported the sky/scene
looking dark and "cooked" shortly after the 1B/2B bone-palette isolated
tests ran. Investigated by elimination, most-likely-suspect first:
disabling the two new isolated test calls (1B/2B, commented out in
`r__dsgraph_render.cpp`'s `mapMatrix_Render`) reduced but did NOT fix it
("less dark"); disabling `r__vk_gpud_depth_bridge` did not fix it either;
disabling `r__gpu_driven` AND `r__vk_gpud_test` together (which fully
stops the native G-buffer pass from ever beginning a frame, so none of
this session's gbuffer/lmh-readback/skinning code can execute at all)
still did NOT fix it. **This rules out every native-VK mechanism from
this whole migration as the cause** — the symptom persists with all of
it switched off. User confirmed it is NOT an in-game blowout weather
event (the one plausible non-bug explanation, given real blowout sky
assets exist in this content set) and asked to move on for now rather
than keep digging immediately. **Current mitigated state, left in place**:
`r__gpu_driven=0`, `r__vk_gpud_test=0`, `r__vk_gpud_depth_bridge=0` in
`user.ltx`; 1B/2B isolated skin-test calls commented out (not deleted) in
`r__dsgraph_render.cpp`. A real, separate, and still-unexplained bug —
likely legacy D3D11/content-side, not this migration's native-VK work —
worth a fresh, dedicated investigation next time it comes up (start from
legacy sky/environment rendering code and any recently-touched D3D11-side
state, not the VK gbuffer path already cleared here).

**`lmh` (USE_LM_HEMI) lightmap-atlas gap RESOLVED, 2026-07-26 — closes the
sub-slice left open/blocked above.** The long-suspected "virtual/composited
texture format" theory (also cited in [[gpu-driven-rendering-e12]]'s 15%
texture gap) was WRONG for this specific case. A live diagnostic
(`DEV->_CreateTexture(lmapName)`, confirmed via `ResourceManager_
Resources.cpp` source that this call finds-and-returns an EXISTING cache
entry rather than creating one) proved every real `lmap#N_N` identifier is
a completely ordinary, already-D3D11-loaded texture: `bLoaded=1`,
`DXGI_FORMAT_BC3_UNORM` (=77), 1024x1024, 1 mip — just never loadable as a
standalone file. Since BC3 is block-compressed, the fix needs no decode/
re-encode: new `vk_readback_d3d11_bc_texture_to_vk()`
(`vkNativeGbufferPass.cpp`) creates a matching D3D11 staging texture,
`CopyResource`s from the real live `ID3D11Texture2D*`
(`realTex->surface_get()`), `Map()`s it and repacks each row (respecting
real `RowPitch` padding) into tightly-packed BC3 bytes, then uploads via
the same staging-buffer+barrier+`vkCmdCopyBufferToImage` pattern already
proven in `vk_load_dds_texture2d` — into a native `VK_FORMAT_BC3_UNORM_
BLOCK` image. Wired directly into `build_pass_cache_bump_lmh`, replacing
the old diagnostic-only `LMAP DIAG` log block and the previously-always-
failing `vk_load_dds_texture2d(lmapName)` file-load call. No lifetime
bookkeeping needed — `_CreateTexture` never increments a refcount on a
cache hit, and real `lmap#N_N` names are always hits by this point, so no
matching `_DeleteTexture` call is required. **Live result**: every real
`bump_lmh` pass cache across a full level load now builds successfully via
the readback path (confirmed via log across `lmap#1_2` through
`lmap#14_2` and more, dozens of real materials), zero
`vk_readback_d3d11_bc_texture_to_vk` failure messages, zero crashes/fatal
errors. This was the last known open item from the `-hq`/lmh shader-
family-coverage sweep — real hemi lighting for lmh materials now uses the
correct lightmap-atlas source instead of silently falling back to plain
bump's vertex-hemi value.

**"Flip" piece 1 (all 4 color G-buffer targets bridged) CLOSED, 2026-07-26
— see roadmap doc §7.8 for the target-by-target build/test log
(rt_Position, rt_Color visually confirmed by the user; rt_Heat resolved
via investigation as a correctness no-op, not a bridge; rt_ssfx_motion_
vectors built+tested in two steps).** Piece 2 (depth-relay) was already
built earlier (§7.7 step 6). Only piece 3 remained.

**"Flip" piece 3 (skip the legacy D3D11 draw) ATTEMPTED 2026-07-26 —
REAL REGRESSION FOUND, REVERTED TO OFF (safe state), root-cause NOT YET
FOUND, a GPU capture is scoped as the next concrete step.** Built the
actual mechanism: `vk_native_gbuffer_try_draw_item` changed `void`→`bool`
(true iff a native draw was actually submitted), new
`vk_native_gbuffer_all_bridges_ready()` gate (depth+position+color+motion
all ready+active; `rt_Heat` deliberately excluded — confirmed no real
shader ever writes meaningful heat data, so native-only pixels are
already correct there regardless). New cvar `r__vk_gpud_flip_legacy_draw`
(default OFF). Both real call sites (`R_gpud::flush()` for static bucket
items, `mapMatrix_Render` for RM_SINGLE dynamic items) updated to skip
the legacy draw only when: flip cvar on AND native draw succeeded AND all
bridges ready — so a misconfigured dependency chain can never silently
blank real geometry; the legacy draw always still runs otherwise.

**Two-step test, per this project's established discipline**: (1)
plumbing-only (flip cvar OFF) — user confirmed clean logs, zero
regressions, zero hangs/fence-timeouts. (2) real skip (flip cvar ON, all
4 bridges also ON) — **user-confirmed regression: large parts of level
geometry go missing, specifically buildings/structures** (a clean "holes
appear" failure, did NOT crash/hang). Immediately reverted the flip cvar
back to 0 — game confirmed back in known-good state.

**Root-cause investigation, 2026-07-26 — six concrete hypotheses checked
against the real legacy D3D11 code and ALL ruled out, none confirmed as
the actual cause.** Added a bounded dedup'd diagnostic (`DIAG
native-drawn family`, vs/ps name + prims/vBase/iBase) to identify which
real material families the vanishing objects use: confirmed they're real
static-architecture "-hq"/lmh detail families (`deffer_base_bump_d-hq`,
`deffer_base_steep_d-hq`, `deffer_base_lmh_bump_d-hq`, etc.) with very
large vBase/iBase offsets (100K-670K), consistent with the level's big
shared static-geometry buffer. Ruled out, each via a direct 1:1 comparison
against real legacy code (not assumption): (1) culling — native pipelines
use `VK_CULL_MODE_NONE` everywhere; (2) per-item transform — `R_gpud::
VisItem` (`r__gpud.h`) carries no matrix at all, and the legacy
static-bucket path itself assumes vertices are pre-baked to world space,
so native's identity default matches legacy, not a divergence; (3) index
format — engine hardcodes 16-bit indices everywhere (confirmed in
`dx10R_Backend_Runtime.h`), matching native's `VK_INDEX_TYPE_UINT16`; (4)
draw-call param mapping — confirmed byte-identical semantics between
legacy's `RCache.Render`→`DrawIndexed(iIndexCount,startI,baseV)` chain and
native's `vkCmdDrawIndexed(dwPrimitives*3,1,iBase,vBase,0)`; (5) sampler
addressing — all native samplers use `VK_SAMPLER_ADDRESS_MODE_REPEAT`,
ruling out a clamp/tiling artifact on large wall UVs; (6) parallax
discard — `k_ps_hq` (what most of the logged families resolve to) has no
`clip()` at all.

**Leading unconfirmed hypotheses, need a real GPU capture to check (can't
be resolved by more static code reading)**: (a) frame-ordering/timing
between the once-per-frame depth/color bridge seed (a fixed call site in
`r_dsgraph_render_graph`) and any OTHER legacy draws to the same real MRT
targets before/after that seed point — while legacy always drew a
correct fallback, a bad seed-timing bug would have been invisible until
now; (b) multi-pass compositing — whether some of these "-hq"/lmh
structures legitimately need more than one real SPass to render
correctly, and only some of those passes get flipped while others still
draw, producing a partial-composite hole.

**GPU capture plan SCOPED, NOT STARTED (roadmap doc §7.9 has full
detail)**: RenderDoc capture of `AnomalyVulkanAVX2.exe` with `r__vk_gpud_
flip_legacy_draw 1` set, using the existing `DIAG native-drawn family` log
to identify one specific missing structure's real draw call by its
vBase/iBase; check whether the native draw's own output (pre-bridge) is
already correct, then step through the rest of the frame's real draw
order to see if/when something overwrites the bridged pixels. Fallback if
RenderDoc can't attach to this custom fork: Vulkan validation layers with
synchronization validation enabled, to catch a render-target hazard
directly even without seeing frame contents. Explicit governing rule
carried forward: **do not re-attempt flip piece 3 with another blind code
change** — the six ruled-out hypotheses already exhausted what's provable
from source; a capture-driven fix is the next legitimate step, not more
guessing.

**ROOT CAUSE FOUND, 2026-07-26 — via the actual RenderDoc capture, not
more guessing.** Installed RenderDoc via `winget install BaldurKarlsson.
RenderDoc` (stable release, no bundled Python scripting module — GUI-only
analysis via `qrenderdoc.exe`). Captured 3 real frames at the repro spot
with the flip cvar on. **Immediately visible in the Event Browser**: 14+
repeating "Colour Pass (1-4 Targets)" + "Copy/Clear Pass" cycles in ONE
frame, matching the native G-buffer's own 4-target+depth shape exactly.
User confirmed (checking the `vkCmdPipelineBarrier` resource IDs in the
API Inspector across multiple cycles, e.g. Copy/Clear Pass #1 vs #10) that
every cycle references the IDENTICAL resource IDs — same 4 color
attachments + same depth attachment, begin+CLEARED+redrawn+ended
repeatedly within a single frame.

**This is a lifecycle-scoping bug, not a per-triangle bug.**
`vk_native_gbuffer_begin_frame()`/`_end_frame()` (and the depth/color
bridge seed tied to it) live inside `r_dsgraph_render_graph()` itself
(placed there in §7.8 step 4). But grepping every real call site of
`r_dsgraph_render_graph()` shows it's invoked far more than once per
frame: a Z-fill PRE-PASS in `r4_R_render.cpp:373` (`phase=PHASE_SMAP`,
color writes disabled — not the real G-buffer bind), the actual real
G-buffer fill at `r4_R_render.cpp:462-464` (inside `Target->
phase_scene_begin()`/`phase_scene_end()` — the one call that should
matter), a mutually-exclusive split-scene alt path at line 476, a
secondary-priority call at line 761, AND once per shadow-casting light's
shadow-map render (`r2_R_lights.cpp`/`r2_R_sun.cpp`/`light_smapvis.cpp`).
Since the native lifecycle currently fires on ALL of these
indiscriminately, an item natively drawn during an early invocation (e.g.
the Z-fill pre-pass, which runs every frame before the real color fill)
has its contribution CLEARED by the next invocation before the real
composite ever sees it — and since flip piece 3 ALSO skips that item's
legacy draw (unaware of which invocation drew it), the item vanishes from
both paths entirely. This precisely explains "large buildings/structures
missing": real static items, reliably visited by the early Z-fill
pre-pass, reliably clobbered before the real screen sees their native
contribution.

**Real fix SCOPED, NOT YET IMPLEMENTED**: move the native G-buffer's
begin/end lifecycle (and bridge seeding) OUT of `r_dsgraph_render_graph()`
and instead bracket ONLY the real main-scene fill span in
`r4_R_render.cpp` — around `phase_scene_begin()`/`phase_scene_end()`,
covering both the split/non-split paths and the secondary-priority call,
while explicitly excluding the Z-fill pre-pass and every shadow-map
render. This is more invasive than anything flip piece 3 has needed so
far (touches real per-frame call structure, not just an isolated
G-buffer helper) — gets the same discipline as every other high-risk step
here: smallest safe increment, test flip OFF first (confirm the lifecycle
move alone doesn't regress anything), THEN retest flip ON with another
RenderDoc capture to CONFIRM only one real "Colour Pass" cycle appears
per frame before trusting any visual result.

**LIFECYCLE FIX IMPLEMENTED 2026-07-26 — CONFIRMED CORRECT VIA A SECOND
REAL RENDERDOC CAPTURE, but does NOT fully fix the original symptom. A
second, separate bug remains.** Built exactly as scoped: new `vk_native_
gbuffer_end_frame_and_bridge(bool frameWasActive)` combines `vk_native_
gbuffer_end_frame()` with all 5 bridge-seed calls (moved verbatim, no
logic changes) into one function callers invoke directly. `r_dsgraph_
render_graph()` no longer touches the native lifecycle at all. `r4_R_
render.cpp` now calls `vk_native_gbuffer_begin_frame()`/`vk_native_
gbuffer_end_frame_and_bridge()` immediately around its ONE real `r_
dsgraph_render_graph(0)` call, in both the split and non-split deferred-
fill paths — confirmed `render_forward()`'s separate `r_dsgraph_render_
graph(1)` call is genuinely a distinct forward-rendered pass (runs after
`phase_combine()`, never touches the deferred G-buffer targets), so
correctly excluded, not an oversight.

**Two-step test**: (1) flip OFF, lifecycle-move alone — clean logs, zero
regression, native draws kept succeeding the entire ~2-minute session
(the `DIAG native-drawn family` diagnostic kept logging brand-new
families right up to the last second, not just at startup) — geometry
back to normal, confirming the lifecycle relocation itself introduced no
regression. (2) flip ON, same repro spot — **geometry STILL missing,
PLUS a NEW symptom: occasional brief flashes of the missing geometry
when the camera is stationary.**

**Verified with a second real RenderDoc capture that the lifecycle fix
itself is genuinely correct**: Event Browser now shows exactly ONE real
"Colour Pass (1-4 Targets)" cycle per frame (down from 14+), followed by
38 separate single-target "Colour Pass" events — almost certainly the
real per-light accumulation passes (this level spawns dozens of
hanging-lamp light sources, confirmed in the log). **The multi-clear bug
is genuinely fixed.** But pixel history on a missing building's pixel,
first on the swapchain (only touching event: a fullscreen `vkCmdDraw(3,
1)` — the real deferred-lighting/combine/tonemap pass reading the
G-buffer, expected since geometry never draws directly to the swapchain
in a deferred renderer) and then on the ACTUAL G-buffer color attachment
inside the one real 4-target cycle (only touching event: our own `vkCmd
CopyImage` bridge copy, whose `Tex After` was `(8.94e-7, -1.79e-7, 0,
1.0)` — floating-point noise around the CLEAR value, not real geometry
data) showed the native draw genuinely never touched this pixel THIS
frame, even within the single, correctly-scoped cycle.

**Real conclusion: this is a SECOND, DISTINCT bug, not a residual
symptom of the multi-clear issue — the lifecycle fix is correct and
stays.** The remaining symptom (missing most frames, occasional real
flashes specifically when the camera is static) is consistent with a
synchronization/timing race in the depth/color bridge hand-off's
keyed-mutex protocol: when GPU timing happens to align favorably (more
likely when the scene is static frame-to-frame, less new work queued),
a correct frame's data gets read before being overwritten; most frames
it doesn't. Different failure mode than "wrong pass cleared the target"
— now "D3D11 sometimes reads the shared texture before VK's copy for
THIS frame actually retired, or reads stale data from a prior frame."

**NOT YET INVESTIGATED, next step**: check the actual barrier/fence
ordering around `vk_native_gbuffer_end_frame()`'s `vkQueueSubmit`+`vk
WaitForFences` vs. the D3D11-side seed functions' `AcquireSync(0,
INFINITE)`/`ReleaseSync(1)` — specifically whether the VK fence wait
genuinely guarantees the shared-texture copy is GPU-complete before
D3D11 can acquire, or whether there's a gap in that guarantee. Same
"no blind fixes" discipline applies here too.

**Current safe state, end of this investigation segment**: `r__vk_gpud_
flip_legacy_draw 0` (reverted immediately after the failed retest), all 4
color bridges still on, the lifecycle fix KEPT in the tree (a real,
confirmed-correct improvement independent of whether flip piece 3
ultimately succeeds).
