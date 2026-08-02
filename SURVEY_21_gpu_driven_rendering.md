# SURVEY 10 — GPU-Driven Rendering (E1.2)

*Surveyed 2026-07-19 against the R5VK hybrid build (D3D11 renders, VK presents). All
paths verified in source; line refs are current as of this date.*

## Executive summary

The renderer is a textbook 2000s immediate-mode pipeline: CPU walks portal/sector +
spatial DB, CPU software-rasterizes an occlusion buffer (HOM), CPU sorts every draw
into a 7-level state tree **every frame**, then issues one non-instanced `DrawIndexed`
per mesh part with a full state/constants apply between draws. **There is no instancing
and no indirect draw anywhere in the codebase** (only grass fakes instancing via
constant registers). The CPU cost is therefore `draw_count × (sort + state-apply +
cbuffer-flush + virtual dispatch)` — this is the budget E1.2 reclaims for the co-op
server sim.

Two structural facts make the lift smaller than it looks:

1. **Static level geometry is already pooled.** Every static visual references shared
   VB/IB containers by ID with `vBase`/`iBase` offsets (`FVisual.cpp:50-110`,
   `RImplementation.getVB(ID)`). A draw is already just `(vBase, iBase, iCount)` into
   a shared buffer — exactly the shape MultiDrawIndirect wants. No geometry rebake
   needed for statics.
2. **Per-instance data is already collected in flat arrays.** The dsgraph leaf items
   (`_NormalItem` / `_MatrixItem`, `r__dsgraph_types.h:74-92`) are POD entries with
   visual pointer + transform (+ `PrevMatrix` for E1.1 motion vectors). Converting
   "iterate and draw" into "write instance buffer + indirect args" is a transform of
   existing data, not a new collection pass.

The hard ceiling: **D3D11 has no MultiDrawIndirect.** Only single
`DrawIndexedInstancedIndirect`. Real GPU-driven submission (one CPU call, N draws,
GPU-decided count) needs native VK (`vkCmdDrawIndexedIndirectCount`, core 1.2) — i.e.
E1.2's end-state depends on E0.2. There is a meaningful D3D11-compatible half-step
(see Phase A below) that already collapses draw counts by 10-50× for statics.

---

## 1. Frame flow (who calls what)

```
CRenderDevice::FrameMove/Render (device.cpp:451)
  seqRender.Process(rp_Render)
    IGame_Level::OnRender / CMainMenu::OnRender
      Render->Calculate()            r2_R_calculate.cpp:13  — SSA thresholds, camera sector, lights
      Render->Render()               r4_R_render.cpp:~293
        rmNormal()
        [z-prepass] render_main(m_zfill, false)      r4_R_render.cpp:323
        render_main(Device.mFullTransform, true)     r4_R_render.cpp:370  — main visibility+build
        r_dsgraph_render_graph(prio)                 r__dsgraph_render.cpp:363 — sorted submit
        ... deferred phases (scene/smap/lights/combine), each re-walking sub-graphs
```

`render_main` (`r4_R_render.cpp:19-172`) per view (main + every shadow map!):
- `g_SpatialSpace->q_frustum` → `lstRenderables` (dynamic objects), CPU sort front-to-back
- `PortalTraverser.traverse` (`r__sector_traversal.cpp:19`) — recursive portal clip,
  builds per-sector frustum lists; options VQ_HOM+VQ_SSA+VQ_FADE
- statics: per visible sector, `add_Geometry(sector->root())` → hierarchical AABB walk
  (`add_leafs_Static`, `r__dsgraph_build.cpp:909`) with per-node `HOM.visible()` test
- dynamics: per renderable, sphere-vs-frustum + `HOM.visible()`, then
  `renderable->renderable_Render()` → object pushes its visuals via `add_Dynamic`

## 2. Culling inventory (all CPU)

| System | Where | What it does | GPU-driven fate |
|---|---|---|---|
| Portal/sector traversal | `r__sector_traversal.cpp`, `r__sector.cpp` | recursive portal frustum clipping, per-sector frustum lists | keep short-term (cheap, effective indoors); replaced by GPU HiZ (E1.3) eventually |
| HOM software occlusion | `HOM.cpp` (444 lines) | CPU-rasterized occluder mesh, per-AABB visibility+depth test; MT-rendered (`MT_CALC` marker r4_R_render) | replaced by GPU HiZ (E1.3) — do together with E1.2 Phase B |
| Spatial DB | `ISpatial_DB::q_frustum` | loose octree query for dynamics | keep (feeds CPU list; fine) |
| SSA discard/LOD | `CalcSSA` (`r__dsgraph_build.cpp:28`), `r_ssaDISCARD/LOD_A/LOD_B` | screen-space-area contribution culling + LOD select | port into culling CS (trivial: R/distSq vs threshold) |
| `IsValuableToRender` | build path | size/dist heuristics | port into culling CS |

## 3. Submission: the dsgraph state tree

`r__dsgraph_types.h`: draws are keyed into nested `FixedMAP`s —
**VS → GS → PS (→HS/DS) → constant-table → state-block → texture-list → item vector**,
two parallel trees (`mapNormal` = statics/identity-xform, `mapMatrix` = per-object
xform), × `SHADER_PASSES_MAX` passes × priority buckets. Plus flat sorted maps for
alpha (`mapSorted`), HUD, water, landscape, distort, LODs.

`r_dsgraph_render_graph` (`r__dsgraph_render.cpp:363-460`): at **every level** of the
tree it extracts nodes into a vector and `std::sort`s by SSA (or lexicographic for
textures) — 6 sort layers deep, every frame, per pass — then descends, setting state at
each level (`RCache.set_VS/GS/PS/Constants/States/Textures`), and at the leaf sorts the
item vector *again* and issues per-item draws (`mapNormal_Render` / `mapMatrix_Render`,
lines 29-70; matrix items additionally do `set_xform_world` + `apply_object` +
`apply_lmaterial` per item).

This tree IS the state-bucketing a GPU-driven renderer needs — the buckets just need to
become persistent (hash-keyed, not rebuilt/resorted per frame) with instance arrays as
leaves instead of draw loops.

## 4. Backend per-draw cost

`CBackend::Render` (`dx10R_Backend_Runtime.h:284-331`): per draw —
`SRVSManager.Apply()`, `ApplyRTandZB()`, `ApplyVertexLayout()`, `StateManager.Apply()`,
`constants.flush()` (uploads dirty cbuffers — `m_WVP` recomputed per object via
`set_xform_world`), then `DrawIndexed`. All immediate-context, single-threaded.
`stat.calls/verts/polys` counts exist (shown as DIP in rs_stats) — use for baselining.

## 5. Geometry storage by class

| Class | Storage | Draw shape | GPU-driven difficulty |
|---|---|---|---|
| Static level (walls, props, trees MT_TREE_*) | **shared pooled VB/IB**, offsets per visual | 1 DrawIndexed per mesh-part | **easy — the target of Phase A** (trees add per-visual xform+wind consts) |
| Skinned (NPCs, weapons) | per-mesh VB; HW skinning via `sbones_array` cbuffer (bone matrices per draw, `SkeletonX.cpp:230`); SW path streams pre-skinned verts into the dynamic VB | 1 draw per mesh-part per object | hard — defer (bone data per instance is large; candidates: bone SB + SV_InstanceID lookup) |
| Grass/details | geometry duplicated ≤64× in VB, per-instance data in vertex-constant registers (`DetailManager_VS.cpp:52-54` `hw_BatchSize`) | 1 draw per ≤64 instances | medium — modernize to real instancing w/ structured buffer; big win (grass is the top draw-count consumer outdoors) |
| Particles | CPU-generated verts streamed into dynamic VB | 1 draw per system | leave |
| LODs (billboard imposters) | `r__dsgraph_render_lods.cpp` batched quads | already batched | leave |

## 6. API ceiling (the E0.2 dependency)

- **D3D11 (current hybrid):** `DrawIndexedInstanced` + single-shot
  `DrawIndexedInstancedIndirect`; CS can write instance/arg buffers. **No
  multi-draw-indirect, no GPU-decided draw count** (one indirect call per material
  bucket is the floor). No bindless. Currently the engine uses NONE of these — not
  even plain instancing.
- **Native VK (E0.2):** `vkCmdDrawIndexedIndirect` with `drawCount` +
  `vkCmdDrawIndexedIndirectCount` (GPU-written count, core 1.2), descriptor indexing
  (bindless textures) to collapse texture buckets, timeline semaphores. This is where
  "one submit, whole scene" lives.

**Implication:** E1.2 should be built as data-structure work that pays off twice: the
instance/bucket/arg-buffer architecture is API-agnostic; D3D11 executes it as
one-indirect-per-bucket (Phase A), native VK later executes the same buffers as MDI
(Phase B) with no re-architecture.

## 7. Proposed phasing

**Phase A — static-mesh instanced-indirect on D3D11** *(standalone win, no E0.2 dep)*
1. Persistent bucket table: key = (pass, VS, PS, state, texture-list) — reuse dsgraph
   keys, but keep buckets alive across frames; leaf = growable instance array
   `{ world, prev_world, lod, visual_id }` in a structured buffer.
2. Static visuals get a stable `draw_record` = `(vBase, iBase, iCount, bucket_id,
   bounds)` registered at level load (data already exists in `Fvisual`).
3. Frustum+SSA culling CS over all static draw_records → writes per-bucket visible
   instance list + `DrawIndexedInstancedIndirect` args. (HOM stays CPU-side initially:
   coarse per-sector CPU pass marks sector visibility, CS culls within.)
4. Submit: per bucket — bind state once, one indirect draw. Shaders gain
   `SV_InstanceID` → structured-buffer transform fetch (touches deferred VS set; the
   E1.1 MV work already threaded `m_wvp_prev` through these shaders, prev-transform
   per instance slots in naturally).
5. Expected: static DIP count collapses from thousands to ≈ bucket count (dozens);
   z-prepass and SMAP phases (currently re-walking everything per shadow view — the
   biggest multiplier) reuse the same records with per-view culling dispatches.
   Grass modernization (real instancing) rides the same infra.
6. **Not** in scope: skinned, particles, alpha-sorted (stay on the legacy path —
   dual-path renderer is expected and fine).
7. ~~Careful: lmaterial/`apply_object` per-draw constants~~ **SIZED (2026-07-19): the
   lmaterial risk is negligible for Phase A.** `apply_lmaterial` (`r4.h:275`) sets 5
   float4s: `L_material` (o_hemi, o_sun, –, mtl), `hemi_cube_pos/neg_faces`, hotness,
   glowing. Shader-side audit of every consumer:
   - `L_material.x/.y` (hemi/sun) + `hemi_cube_*` (6 floats) + hotness + glowing are
     consumed **only by model shaders** (`deffer_model_*.vs`, `deffer_eft_weapon.vs`,
     scope shaders) — i.e. dynamics, outside Phase A scope.
   - Static shaders (`deffer_base_*.ps`) read only `xmaterial`, which the shader db
     defines as either a compile-time literal (`1/4`) or `L_material.w` = the bound
     texture's `T->m_material`. The texture list is already part of the bucket key →
     **mtl is a per-bucket constant, zero per-instance bytes.** Static lighting itself
     comes from lightmaps/vertex data, untouched.
   - For the later dynamics phase: 8 floats/instance (hemi, sun, 6 hemicube) = 32 B
     (16 B as halves); hotness/glowing only exist on heat-vision/silencer objects —
     keep those on the legacy path or in a rare side-buffer. CROS ambient sampling
     (the data source) is CPU raycast-based and stays CPU; it writes instance records
     instead of constants — no GPU blocker.

**Phase B — native VK MDI** *(after E0.2)*: same buffers via
`vkCmdDrawIndexedIndirectCount`, bindless textures collapse the texture dimension of
the bucket key, one/few submits per view.

**Phase C — GPU occlusion (=E1.3)**: depth pyramid from z-prepass, two-phase cull
(prev-frame HiZ → render → re-test), retire HOM + portal traversal for the main view.

## 8. Measurement plan (before writing code)

Baseline with the Rostok frametime protocol (`TEST_SCENARIO.md`):
- `rs_stats` DIP/verts/polys in main view vs SMAP phases (`stat.calls` split exists)
- `Device.Statistic`: RenderCALC (build/visibility), RenderDUMP (submit), RenderDUMP_SKIN
- Target metric for E1.2 exit: render-thread ms at fixed scene, DIP count, and CPU
  headroom % vs this baseline.

## 9. Key symbols index

- `r__dsgraph_types.h` — bucket-tree types, `_NormalItem`/`_MatrixItem`
- `r__dsgraph_build.cpp:909 add_leafs_Static`, `:41 r_dsgraph_insert_dynamic`, `:28 CalcSSA`
- `r__dsgraph_render.cpp:363 r_dsgraph_render_graph` (the 6-layer sort), `:29/:51 leaf renders`
- `r4_R_render.cpp:19 render_main` (visibility), `:323 z-fill`, `:370 main`
- `r__sector_traversal.cpp:19 CPortalTraverser::traverse`; `HOM.cpp` (software occlusion)
- `FVisual.cpp:50-110` (pooled VB/IB load), `:215 Render` (leaf draw)
- `dx10R_Backend_Runtime.h:284 CBackend::Render` (per-draw apply chain)
- `DetailManager_VS.cpp:52` (grass constants-instancing, `hw_BatchSize` ≤64)
- `SkeletonX.cpp` (skinning: `sbones_array` cbuffer / SW pre-skin stream)
- Stats: `RCache.stat.calls`, `Device.Statistic->RenderDUMP*`
