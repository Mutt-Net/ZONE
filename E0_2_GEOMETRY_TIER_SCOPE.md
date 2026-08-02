# E0.2 — Real-Geometry Tier: Scope & Sprint Assessment

*Written 2026-07-23, after closing out the draw-by-draw post-process backlog opened by
`E0_1_VK_IMPLEMENTATION_PLAN.md` (2026-07-20). That plan's own phased structure (§7)
assumed a single continuous migration sweeping outward from post-process to
scene/G-buffer fill, built on an `SPass`-keyed pipeline cache (§2). **That architecture
was never built.** What actually shipped instead — 18 phases, all fullscreen
post-process passes, bridged via keyed-mutex D3D11↔VK texture interop — is a different,
lower-risk path that the old plan didn't anticipate as a standalone strategy. This
document reconciles the two: assesses what's actually left, why it's a different risk
category, and what decision the next sprint actually needs to make before any more
phase-by-phase work starts.*

---

## 0. Where the draw-by-draw backlog actually ended

18 phases DONE and verified live (bloom → fakescope → postprocess/HDR10-tonemap →
phase_downsamp; full list in `e0-1-vk-implementation-progress.md`). Three infra
primitives proven via self-test: compute pipelines, blend-state pipelines, MRT. Beyond
that:

- **The entire `ssfx_*` shader family (6 candidate phases, 16 files) is CLOSED** — the
  engine's own startup diagnostic confirms these shaders are not installed on this game
  build at all. Not a bytecode/effort problem; the content doesn't exist here.
- **`ssfx_taa` is DEPRIORITIZED** — its D3D11 baseline has at least two unrelated,
  pre-existing rendering bugs (a scope-mask-texture interaction with the already-shelved
  [[scope-render-bug-shelved]] bug, and a second unresolved motion-dependent artifact),
  found via live A/B testing before any VK code was written for it. Not worth building
  new VK infra to faithfully port a broken baseline.
- **Everything else ever scoped as tractable is now done.** There is no remaining
  candidate that fits the established pattern (fixed small draw count, fullscreen
  triangle, keyed-mutex texture bridge, self-contained within one frame).

What's left is a structurally different category, all previously scoped 2026-07-22 and
re-confirmed accurate today (verified via fresh grep, §2 below):

| Candidate | Why it doesn't fit the pattern |
|---|---|
| `combine_1` (sky-composite half of `combine`) | Multi-input alpha-blended composite, never fully scoped depth-wise |
| Lighting accumulation (point/spot/direct/reflected) | Real light-volume meshes + stencil-shadow-volume read-modify-write + per-frame variable light count |
| Shadow maps (`smap_direct`/`smap_spot`) | Not a self-contained pass — IS the engine's core scene-graph traversal + material dispatch, pointed at a different camera |
| Particles | Per-particle billboard geometry, variable per-frame count |
| HUD | Real weapon-model/UI geometry |
| Sky | Real skybox/sun-disc/cloud mesh |
| Wallmarks | Real decal-quad geometry, variable count, drawn by a separate engine subsystem (`WallmarksEngine.cpp`) |
| Water surface mesh | Real in-world geometry (its two post-process-shaped sub-pieces, `ssfx_water_blur`/`waves`, are already closed — same missing-SSFX-content finding as the rest of that family) |

---

## 1. The actual common blocker: four infra categories, all currently at zero

Verified fresh via grep across `Layers/xrRenderVK/` (2026-07-23, all 26 `.cpp` files) —
**not a stale claim, checked today**:

- `vkCmdBindVertexBuffers` / `vkCmdBindIndexBuffer` / `vkCmdDrawIndexed`: **zero matches,
  anywhere.** Every one of the 18 done phases draws a hardcoded fullscreen triangle
  generated in the vertex shader itself (`o.pos = float4((vid<<1)&2, vid&2, ...)`) — no
  real vertex buffer has ever been bound by any VK code in this codebase.
- `VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT` / `VkPipelineDepthStencilStateCreateInfo`
  / any depth-stencil attachment in a `vkCmdBeginRendering` call: **zero matches.** Every
  pipeline built so far is color-attachment-only (`vkSimplePipeline`/`vkMrtPipelineTest`).
- VMA buffer creation (`vmaCreateBuffer`) exists, but **only ever for uniform buffers**
  (per-phase constant data, tiny, CPU-written every frame) — never for vertex/index data.
- No `SPass`-keyed (or any other) pipeline cache exists — every `vkXxxLive.cpp` file
  hand-builds and owns exactly one pipeline for exactly one shader pair, decided at
  compile time. This is fine for a fixed, known-in-advance shader set (post-process);
  it does not generalize to "whatever material a given mesh happens to use."

These four gaps — **geometry buffers, depth-stencil pipelines, a real per-mesh pipeline
cache, and per-frame-variable draw submission** — are shared prerequisites for every
single remaining candidate in the table above. None of the 18 done phases needed any of
them; that's *why* they were tractable as a draw-by-draw sweep and why the remaining
list isn't.

---

## 2. The strategic fork this surfaces (the actual sprint-0 decision)

`E0_1_VK_IMPLEMENTATION_PLAN.md` §2 recommended exactly this infra — an `SPass`-keyed
`VkPipeline` cache — as *the* E0.1 deliverable, specifically because it's the only
design that generalizes to the engine's real material-dispatch system (many distinct
shaders, chosen per-mesh at draw time, not known in advance). `ZONE_ENGINE_ROADMAP.md`'s
E0 acceptance criteria (threaded command submission, DX12 demoted to legacy, full
feature parity) assume this architecture gets built and D3D11 eventually goes away
entirely.

**What actually got built instead is a second, parallel, much lower-risk architecture**
— one pipeline per hand-picked post-process phase, bridged to D3D11 via keyed-mutex
texture interop, D3D11 still driving 100% of scene/geometry rendering forever. This
was the right call for the post-process backlog (proved 18 phases fast, low-risk,
individually revertible) but it **does not lead toward the roadmap's E0 acceptance
bar on its own** — no amount of additional keyed-mutex post-process phases threads
command submission or removes D3D11, because D3D11 never stops owning the actual
geometry/material pipeline under this design.

The real-geometry tier is where this gap becomes unavoidable: every remaining
candidate needs the `SPass`-cache architecture the old plan called for, not more of
the pattern that shipped the last 18 phases. **This means the next sprint's real
question isn't "which geometry phase do we port first" — it's "do we now build the
`SPass`-keyed pipeline cache + geometry infra the original plan specified, accepting
that as its own multi-week infra investment before any visible phase lands, or do we
treat the keyed-mutex draw-by-draw sweep as the effort's natural stopping point and
not chase the roadmap's full-backend-cutover bar right now."**

Both are legitimate answers. Neither is a default — this is the actual decision to
make before scoping individual candidates further.

**RESOLVED 2026-07-23**: commit to building the full infra (`SPass`-keyed pipeline
cache, vertex/index geometry buffers, depth-stencil pipeline support) as its own
milestone. Rationale: the roadmap's E0 acceptance bar (threaded submission actually
exploited, DX12 demoted to legacy) is structurally unreachable by continuing the
draw-by-draw sweep indefinitely — D3D11 remains a single-threaded bottleneck for the
whole frame as long as it owns scene/geometry rendering, regardless of how many more
post-process phases get bridged on top (this is the old plan's own §5 reasoning, not
new). The draw-by-draw tier was a valid, low-risk warm-up (18 phases, 3 proven pipeline
primitives, several real engine bugs found/fixed) but was never going to reach the
roadmap's actual destination on its own. Explicit user confirmation obtained before
treating this as the working plan, given it's a materially larger and riskier
commitment than anything attempted so far.

---

## 3. If the infra investment is chosen: risk-tiered candidate assessment

Assuming the `SPass`-cache + geometry infra gets built, here's how the remaining
candidates rank once that foundation exists (does NOT re-justify skipping the
foundation itself):

**Lower risk, most self-contained once infra exists:**
- **Wallmarks** — decal quads, but `phase_wallmarks()` itself is state-setup-only; the
  actual geometry submission lives in `WallmarksEngine.cpp`, a separate subsystem that
  would need its own audit before this is really "lower risk."
- **Particles** — self-contained subsystem (`dxParticleCustom.cpp`), variable count but
  no stencil/shadow-volume complexity, no scene-graph-traversal dependency.
- **Sky** — bounded geometry (skybox/sun-disc/cloud mesh), fixed small draw count once
  isolated, no per-frame-variable count.

**Medium risk:**
- **`combine_1`** — needs actual scoping (never fully read this session), multi-input
  alpha-blended composite; likely similar complexity to `combine_2` (already done) but
  unverified.
- **HUD** — real geometry but a bounded, small set of models (weapon + UI), no
  scene-graph traversal.

**High risk — genuinely different problem shape, not just "more infra needed":**
- **Lighting accumulation** — stencil-shadow-volume read-modify-write across multiple
  passes is an inherently different pipeline shape (two passes must observe each
  other's depth/stencil writes mid-sequence), plus per-frame variable light count.
- **Shadow maps** — not a phase at all in the sense every other candidate is; it IS the
  engine's core mesh-rendering pipeline (scene-graph culling, skinning, full material
  dispatch) pointed at a second camera. Porting this well means the `SPass`-cache
  infra must already support the ENTIRE material system, not a curated subset —
  effectively the last item to attempt, a proxy for "is the geometry infra actually
  complete," not a phase to schedule early to gain confidence.

---

## 4. Recommendation

1. **Resolve §2's fork explicitly before scoping further** — this is a decision for
   whoever owns the roadmap tradeoff (CPU-reclaim-for-netcode timeline vs. continued
   incremental low-risk wins), not something to infer from "what's next on the list."
2. **If proceeding**: treat the `SPass`-keyed pipeline cache + a VMA vertex/index buffer
   wrapper + depth-stencil pipeline support as their OWN milestone, tested in isolation
   (a synthetic real-mesh triangle draw with depth-stencil, mirroring how Phase 0/1 of
   the original plan proved the post-process path before any real phase used it) —
   *before* attempting wallmarks/particles/sky as the first real consumers.
3. **Do not schedule shadow maps or lighting accumulation early** "to get them out of
   the way" — they're valid stress tests of a complete geometry infra, not confidence-
   building first steps; attempting them first risks conflating infra bugs with
   phase-specific bugs, the same class of mistake this effort has repeatedly had to
   untangle in the post-process tier (e.g. the LUT/dest_rt and validation-layer
   usage-flag bugs).
4. **`combine_1` is worth a real scoping pass** (read the source, not inferred from
   `combine_2`'s shape) before deciding where it sits in this list — currently the
   least-understood item here.

---

## 5. Detailed technical scoping (2026-07-23, after the fork was resolved in favor of
building the real infra)

Read the actual engine-native structures the infra has to hook into, rather than
re-deriving from scratch. **Result: this is better-positioned than the original
2026-07-20 plan assumed** — several of the "needs research" gaps in
`E0_1_VK_IMPLEMENTATION_PLAN.md` §3 turn out to already have engine-native answers,
just never wired to VK.

### 5.1 `SPass`/`SVS`/`SPS` already have VK slots reserved, just never populated

`Shader.h`'s `SPass` (VS+PS+GS+HS+DS+CS refs, a `ref_state`, texture list `T`, constant
list `C`) is exactly the granularity the old plan's §2 called for as a pipeline-cache
key — and `CResourceManager::_CreatePass` already deduplicates identical combinations
into one shared `SPass` instance, for free, today. This was known; what's new: **`SVS`/
`SPS`/`SGS`/`SHS`/`SDS`/`SCS` (`sh_atomic.h`) already each carry a
`VkShaderModule shader_module` field**, guarded by `#ifdef USE_VK`, initialized to
`VK_NULL_HANDLE` and destroyed if non-null — but **never populated anywhere** (confirmed
via full-tree grep: only the ctor/dtor touch it, `create_shader` in `r4.cpp` is still
100% DXBC/D3D11 with no SPIR-V branch). This is inert scaffolding from early VK bring-up,
sitting exactly where the dual-path shader compile (old plan §1) needs to write —
building the SPass-cache doesn't require adding a new field to these structs, just
populating one that already exists at the right place.

### 5.2 Vertex format bridging is LOW risk — the engine already has the converter

`Shader.h`'s `SGeometry` already bundles `ref_declaration dcl` + `ID3DVertexBuffer* vb`
+ `ID3DIndexBuffer* ib` + `vb_stride` as one engine-native object — this IS the
per-mesh geometry description every draw call already goes through. `SDeclaration`
(`sh_atomic.h`) stores `xr_vector<D3DVERTEXELEMENT9> dcl_code` — the original D3D9-style
declaration, kept around specifically "for comparison purposes" per its own comment,
which is exactly the engine-native vertex-layout data the old plan speculated might be
lower-risk than SPIR-V reflection (§3). **Confirmed, concretely**:
`dx10BufferUtils::ConvertVertexDeclaration` (`dx10BufferUtils.cpp`) already converts this
exact `D3DVERTEXELEMENT9` array into a `D3D_INPUT_ELEMENT_DESC` array via two small
lookup tables (`VertexFormatList`: 14 D3D9 decl types → DXGI formats; `VertexSemanticList`:
D3D9 usage enums → HLSL semantic strings). Every DXGI format in that table
(`R32G32B32_FLOAT`, `R8G8B8A8_UNORM`, `R16G16_FLOAT`, etc.) has a directly corresponding
`VkFormat` — writing a third lookup table (`VkFormat` alongside the existing DXGI column)
and a `ConvertVertexDeclarationToVulkan` producing `VkVertexInputBindingDescription`/
`VkVertexInputAttributeDescription` is a small, mechanical, near-1:1 port of code that
already works and is already exercised by every mesh in the game. **This de-risks the
single biggest unknown from the old plan's §3 entirely** — no SPIR-V reflection needed
for vertex input layout at all, matching that plan's own hunch but now confirmed with
the actual source in hand.

### 5.3 Geometry buffer bridging is a DIFFERENT, SIMPLER problem than render-target bridging

`dx10BufferUtils::CreateBuffer` creates vertex/index buffers with `D3D_USAGE_DEFAULT`,
`MiscFlags = 0`, populated once from CPU-side `pData` at creation time via
`D3D_SUBRESOURCE_DATA` — confirmed via every call site checked (`FVisual.cpp`,
`FSkinned.cpp`, `r4_loader.cpp`, the light-volume geometry files below): **these buffers
are written once at load and never touched again**, unlike every render target this
whole migration has bridged so far (written by both APIs every single frame, which is
*why* the keyed-mutex acquire/release protocol exists at all). This means geometry
bridging does NOT need the RT interop machinery's per-frame dance. Two viable, much
simpler approaches, neither requiring new synchronization primitives:
- **(a) One-time shared-handle import**: add `D3D11_RESOURCE_MISC_SHARED_NTHANDLE` to
  the D3D11 buffer creation call, import into VK once after creation, done — no keyed
  mutex needed at all since nothing ever writes to it again after that point. Unverified
  whether NTHANDLE sharing is legal for `D3D11_BIND_VERTEX_BUFFER`/`_INDEX_BUFFER` (only
  ever used for textures in this codebase so far) — worth a 30-minute spike before
  committing to this path.
- **(b) Parallel native VK buffer, same source data**: at the same call site that
  creates the D3D11 buffer, also `vmaCreateBuffer` a VK-owned buffer and upload the same
  `pData`/`DataSize` into it directly — zero interop, zero precedent risk, at the cost of
  double memory for whichever meshes get a VK-native draw path. **Recommended starting
  point** — lower-risk than (a) since it reuses zero unproven cross-API mechanism, and
  the memory cost is negligible for the actual first real consumers (see below).

**Concrete, positive finding for the highest-risk candidate**: lighting accumulation's
light-volume meshes (`r4_rendertarget_accum_point_geom.cpp`/`_spot_geom.cpp`/
`_omnipart_geom.cpp`) are small, static, PROCEDURALLY GENERATED sphere/cone meshes
created once at load (`du_sphere_vertices`/`du_cone_vertices`/`du_sphere_part_vertices`),
not arbitrary per-level mesh data. The actual geometry surface for a first
lighting-accumulation attempt is 3 small fixed buffers, not "the whole game's mesh
database" — meaningfully narrower than §3's "high risk" framing implied. (Depth-stencil
and per-frame variable draw count remain real, separate risks for this candidate —
this only de-risks the geometry-data piece specifically.)

### 5.4 Depth-stencil sharing — SPIKED 2026-07-23, CONFIRMED UNSUPPORTED

Built `vkDepthStencilInteropTest.cpp` (mirrors `vkInteropRoundtripTest.cpp`'s pattern
exactly — bounded 5000ms timeouts throughout, runs once at VK init alongside the other
selftests, cleans up regardless of outcome). Two iterations, both live-tested:

1. **Typed format** (`DXGI_FORMAT_D24_UNORM_S8_UINT` directly on the shared texture,
   `D3D11_BIND_DEPTH_STENCIL | D3D11_RESOURCE_MISC_SHARED_NTHANDLE |
   D3D11_RESOURCE_MISC_SHARED_KEYEDMUTEX`): `CreateTexture2D` rejected outright,
   `hr=0x80070057` (`E_INVALIDARG`).
2. **Typeless format** (`DXGI_FORMAT_R24G8_TYPELESS` base texture + a typed
   `D3D11_DEPTH_STENCIL_VIEW_DESC` (`D24_UNORM_S8_UINT`) layered on top — the
   documented D3D11 pattern for sharing depth resources): **identical failure**,
   `CreateTexture2D` rejected outright, same `hr=0x80070057`.

**Conclusion: direct depth-stencil resource sharing via NTHANDLE+keyed-mutex is
rejected on this driver/hardware regardless of typed vs. typeless format** — not a
format-specific quirk, a real limitation of `D3D11_BIND_DEPTH_STENCIL` combined with
cross-API sharing flags on this stack. **Do not pursue a third format variant** —
two independent attempts failing identically at the same call with the same error
code is a strong, conclusive signal, not a coincidence worth iterating further on.

**Path forward — the copy-based fallback, not direct DSV sharing**: render depth
D3D11-side into an ordinary (non-shared) depth-stencil texture as normal, then add a
small resolve/encode pass that samples that depth value and writes it into a
regular color-format texture (e.g. `R32_FLOAT`, or packed into `R8G8B8A8` if a
narrower encoding suffices) using the shared-texture mechanism ALREADY proven
across all 18 done phases. VK never touches the DSV-bound resource directly — it
only ever sees an ordinary color texture carrying depth values, going through
exactly the same interop path as every phase already shipped. This adds one small
extra pass per depth-consuming phase (cost: one more fullscreen draw + one more
shared texture) but requires zero new interop mechanism — every remaining
real-geometry candidate that needs to READ D3D11's existing depth (shadow-casting
lookups, deferred lighting's G-buffer depth) should be designed around this
resolve-to-color-texture pattern, not around sharing the DSV resource itself.

**Important distinction — this only blocks CROSS-API sharing, not VK-owned
depth-stencil in general**: lighting accumulation's stencil-shadow-volume technique
needs an actual hardware depth/stencil attachment DURING its own VK draws (real
depth-test/stencil-test state, read-modify-write across two passes within the same
VK pass sequence) — this is a fully native, VK-only depth-stencil image
(`VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT`, no `VkExternalMemoryImageCreateInfo`,
no NTHANDLE, never touched by D3D11 at all) and is NOT affected by this finding —
plain native VK depth-stencil attachments have no interop involved and no reason to
be blocked; this simply hasn't been built yet because no phase has needed one. The
two capabilities are separate: (1) native VK depth-stencil for internal use within a
VK-only pass sequence — unblocked, just unbuilt; (2) importing/sharing a D3D11 depth
resource across the API boundary — confirmed blocked, use the color-texture-resolve
fallback above instead.

### 5.5 Material dispatch integration

No new key scheme needs inventing: `SPass::T` (texture list) + `SPass::C` (constant
list) already describe a material's full binding surface generically, and `Shader::E[6]`
/ `ShaderElement::passes` already select which `SPass` a given mesh/technique uses at
draw time. The VK pipeline cache is naturally "a side-table (or a new field) keyed by
`SPass*`, built lazily on first use" — exactly the design the old plan proposed, now
confirmed buildable on the actual current structures without restructuring them first.

---

## 6. Tooling needed for this tier

The post-process tier's debugging toolkit (Vulkan validation layers via
`VkDebugUtilsMessengerEXT`, CPU-side `VkSharedTexRW::d3dRead` staging-texture readback,
isolated `vkXxxTest.cpp` files with hand-computed expected values) got the job done for
18 fullscreen-pass phases. Geometry work needs more:

- **A VK buffer readback helper**, mirroring the existing `VkSharedTexRW::d3dRead`
  texture-readback helper but for `VkBuffer` contents — needed to verify vertex/index
  data actually landed correctly during buffer-bridging bring-up (§5.3), the same way
  every texture bridge so far has been verified via pixel readback. Doesn't exist yet.
- **A depth-stencil spike test**, isolated like `vkInteropRoundtripTest.cpp`/
  `vkMrtPipelineTest.cpp` before it — confirms whether §5.4's sharing question is even
  answerable before any real phase depends on the answer.
- **`VK_EXT_debug_utils` object naming** (`vkSetDebugUtilsObjectNameEXT`) — not currently
  used anywhere (confirmed via grep) despite the debug messenger already being wired up
  since the LUT investigation. Cheap to add, pairs directly with the existing messenger,
  and starts to matter once there are dozens of pipelines/buffers instead of a handful —
  validation-layer errors naming "VkPipeline 0x7f2a91" are much less useful once this
  tier multiplies the object count well past what's been manageable by memory so far.
- **RenderDoc — feasibility UNVERIFIED, do not assume it works.** Worth a cheap early
  spike specifically because this frame straddles two APIs via keyed-mutex handoff;
  RenderDoc's capture model assumes one API context per captured frame and may not
  handle the D3D11↔VK boundary cleanly. If it doesn't work, the existing
  readback-based verification approach (CPU dumps + hand-computed expected values) is
  the fallback, same as every phase so far — but confirm this rather than discovering it
  mid-investigation on a geometry bug, where a working GPU frame-capture tool would save
  real time (the luminance/LUT bug hunts this session both took multiple diagnostic
  passes that a working capture tool could likely have shortened to one).
- **`PIX_EVENT`/`D3DPERF_BeginEvent` markers are DEBUG-only and D3D11-only** (confirmed:
  `dxPixEventWrapper.h` compiles to nothing outside `DEBUG` builds — this whole session's
  testing has been on `RelWithDebInfo`, so these markers have been inert the entire
  time) — no VK-side equivalent exists. Not urgent to fix, but worth knowing these
  markers aren't actually helping today's testing at all, in case that assumption was
  implicit anywhere.
- **Continue the established isolated-test-with-hand-computed-expected-value pattern**
  for the new infra pieces specifically: a synthetic known mesh (a unit triangle or
  cube, not yet a real game asset) drawn through the new geometry pipeline with a
  trivial shader, verified by exact pixel/vertex-position readback — the same rigor bar
  Phase 1/2 of the post-process tier used before any real phase touched the chain.
