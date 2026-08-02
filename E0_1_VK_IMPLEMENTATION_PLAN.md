# E0.1 — Native Vulkan Backend Implementation Plan

*Written 2026-07-20, building on two existing documents: `ZONE_RENDER_REQUIREMENTS.md`
(2026-06-22 source audit + original E0.1-E0.3 work breakdown — architecture sections
below are re-verified against current source, not re-derived) and
`E0_0_RENDER_REQUIREMENTS_SPEC.md` (this session's rigorous MUST/SKIP shader verdicts,
which supersede the older doc's shader counts). One critical finding this session
changes the older plan's build order — see §1.*

## Executive summary

The VK backend today is a hybrid: D3D11 renders 100% of every frame; Vulkan only
presents (swapchain + a fullscreen blit + FSR2 upscale). Roughly 1,450 lines of
genuinely-native VK code exist (`xrRenderVK/`), all of it swapchain/interop/present
plumbing — **zero VkRenderPass, VkPipeline, VkDescriptorSet, or vkCmdDraw exists
anywhere in the codebase.** This is unchanged from the 2026-06-22 audit.

**Critical update since that audit**: someone (a prior session, per code comments and
git-blame-shaped evidence in `r4.cpp`) *did* attempt the older plan's first step —
hooking `CRender::shader_compile`'s pixel/vertex-shader path to emit SPIR-V instead of
DXBC under `USE_VK`. **This caused a total black-screen regression**, fixed earlier in
*this* session by reverting to DXBC-only compilation unconditionally. The mechanism:
flipping shader compilation to SPIR-V while all 69 render phases still execute via
D3D11 `ID3D11Device::CreateVertexShader`/`CreatePixelShader` calls leaves every shader
object null — nothing in the pipeline can use a `VkShaderModule` yet. **This means the
older plan's implicit assumption — a single global compile-path switch, flipped once,
with phase migration following after — is unsafe.** Shader compilation must become
**dual-path per shader** (DXBC for phases still on D3D11, SPIR-V for phases migrated to
native VK), not a one-time global flip. This reshapes the phasing in §7.

**Second material update**: the DX12 backend (`R5`, the sibling "modern API" target)
offers **no reusable prior art** for VK's pipeline/descriptor problem — confirmed by
grep, `dx12HW.cpp` has zero PSO/root-signature code. Per `ZONE_RENDER_REQUIREMENTS.md`'s
own note, DX12 renders via `D3D11On12CreateDevice` — it's a D3D11 hybrid too, just
presenting through a DX12 swapchain. Both "modern" backends are D3D11 hybrids at the
actual draw-call level today; VK is starting this problem from zero, same as DX12 would.

**Third update**: this session's `E0_0_RENDER_REQUIREMENTS_SPEC.md` shrinks the
MUST-support surface further than the 2026-06-22 audit knew — 35 of 123 shader files
(28%) are now individually proven dead (the full SSFX suite, DOF, HDR10 bloom/flare,
HDAO, 3D-fluid sim, `yuv2rgb`, `editor.vs`, low-quality terrain), versus the older
doc's SSFX-only skip list. Every phase-migration plan below should check a phase
against that spec before scheduling work on it — several phases in the older doc's
E0.2 priority list (DOF, HDAO, HDR10 bloom/lens-flare) are now confirmed dead weight
and should be dropped from scope entirely, not migrated.

---

## 1. What changed since `ZONE_RENDER_REQUIREMENTS.md` (re-verified, not re-derived)

Re-checked against current source (2026-07-20):

| Claim in the 2026-06-22 doc | Current state | Delta |
|---|---|---|
| `shaders/r3`: 100 files | **123 files** (`E0_0_RENDER_REQUIREMENTS_SPEC.md` §2) | +23 files since the audit — re-scope against the newer spec, not the old count |
| `vkHW.cpp`: 903 lines | **1,405 lines** | +502 lines — grown substantially (this session's FSR2/interop/diagnostic work); re-audit before relying on old line-number citations |
| `vkShaderCompile.cpp`: 185 lines, "COMPLETE (toolchain, unhooked)" | 187 lines, still unhooked — confirmed accurate, `vk_compile_hlsl_to_spirv` exists and is DXC-validated but `r4.cpp`'s `create_shader`/`shader_compile` call `D3DCompile` unconditionally | Accurate, still the gateway |
| `create_shader` (r4.cpp) "must change for VK" (hypothetical, not yet built) | **A `USE_VK` SPIR-V branch existed at some point and was removed this session** (comment at r4.cpp:1055-1056: "Hybrid phase: the render pipeline is still D3D11 — pixel shaders must be real D3D11 objects (DXBC). SPIR-V modules come later with native VK draws.") | The naive single-switch approach was tried and failed — see executive summary |
| VMA API version 1.1, no dynamic rendering / descriptor indexing extensions | Confirmed unchanged (`vkAllocator.cpp:11`, `vkHW.cpp` `vk_create_device` device extension list: swapchain + Win32 external-memory + keyed-mutex only, no `VK_KHR_dynamic_rendering`, no descriptor-indexing feature struct in the `pNext` chain) | Confirmed — this is a live decision point (§4) |
| `VkFrameResources`: 2 frames in flight, one command pool/buffer per frame | Confirmed unchanged (`vkFrame.h`) — **single command buffer per frame, no threading infrastructure at all** | Confirmed — threading (§6) starts from zero |
| E0.0 spec's MUST list: SSFX skip only | **E0_0_RENDER_REQUIREMENTS_SPEC.md**: 35 confirmed-dead subsystems (SSFX + DOF + HDR10 bloom/flare + HDAO + 3D-fluid + `yuv2rgb` + `editor.vs` + low-terrain) | Larger scope reduction — drop DOF/HDR10/HDAO/3D-fluid from any phase-migration schedule |

**Everything else in `ZONE_RENDER_REQUIREMENTS.md`'s "Source-Audited Architecture,"
"D3D11-Vulkan Interop," and per-file line-count audits (vkSwapchain.cpp,
vkAllocator.cpp, vkFrame.cpp) is re-verified accurate and not repeated here** — read
that doc's §"Source-Audited Architecture" through "DX12 vs VK Comparison" for the full
file-by-file breakdown; this plan assumes that context.

---

## 2. The CBackend/RCache abstraction's fate — recommendation

`R_Backend.h`'s `CBackend` (every draw call's entry point: `set_RT/ZB/Constants/
Textures/Element/Shader/Stencil/Z/AlphaRef/ColorWriteEnable/FillMode/CullMode/Scissor`,
then `Render()` → `DrawIndexed`) is an **immediate-mode, D3D9/D3D11-shaped API**: every
piece of pipeline state is a separate mutable setter call, resolved lazily at draw
time. This has **no 1:1 VK equivalent** — Vulkan bakes blend/depth-stencil/rasterizer/
vertex-input state into an immutable `VkPipeline` object created ahead of draw time,
not set incrementally per call. Rewriting `CBackend`'s existing setters to "translate"
individually into VK calls is not viable; VK has no equivalent of "set blend mode now,
draw later" — the pipeline must already exist before `vkCmdBindPipeline`.

**Recommendation: a new VK-native backend, not a rewrite-in-place of CBackend**, built
around a **pipeline cache keyed on the engine's existing `SPass` object** rather than
individual state setters. This is a real, low-risk hook point already in the codebase:
`SPass` (`Shader.h:92`, confirmed this session during the GPU-driven-rendering work,
`SURVEY_21_gpu_driven_rendering.md`) already bundles exactly the inputs a `VkPipeline`
needs — VS, PS, GS, HS, DS, render state block, constant table, texture list — as one
ref-counted, deduplicated object (`CResourceManager::_CreatePass`, one unique `SPass`
per distinct state combination, already deduplicating identical combinations across
different materials). The natural VK design: extend `SPass` (or a parallel VK-side
cache keyed by the same `SPass*` identity) with a lazily-built `VkPipeline` — first use
of a given `SPass` under the VK path compiles + caches a pipeline; subsequent uses just
`vkCmdBindPipeline`. This reuses proven, working engine architecture instead of
inventing a new state-tracking scheme, and keeps the door open to reusing `SPass` as
the future GPU-driven-rendering bucket key too (this session's E1.2 work already
established `SPass*` as a *within-one-frame* stable identity — see memory
`gpu-driven-rendering-e12.md` for why it must not be cached *across* frames, a
constraint that applies equally here: cache the `VkPipeline` on the `SPass` itself, or
key a side-table by `SPass*` and rebuild if the resource manager retires it, not by
caching across a raw pointer's assumed-eternal lifetime).

**Scope-limiting the CBackend rewrite**: do not attempt to make one unified `CBackend`
serve both D3D11 and VK draws internally. Per the shader-compile lesson (§1), maintain
**two parallel, independently-selectable draw paths per phase** during migration: the
existing D3D11 `CBackend`/`RCache` (untouched, keeps working for un-migrated phases)
and a new, separate VK draw-submission path used only by phases that have been fully
migrated. `R_Backend.h`'s `CBackend` should not be edited at all until every phase has
migrated off it — edit it last, to delete it, not first, to convert it.

---

## 3. Shader pipeline: real gap between "blit works" and "93 engine shaders work"

`vk_compile_hlsl_to_spirv` (`vkShaderCompile.cpp`) is DXC-based, already handles the
engine's FS-backed `#include` resolution (`VkDxcIncludeHandler`, mirrors the D3D
includer exactly — confirmed no shader source changes needed for includes), and
already has the register-to-binding-space shift scheme worked out (`-fvk-t-shift 0`,
`-fvk-s-shift 128`, `-fvk-b-shift 256`, `-fvk-u-shift 384`, all `all`-space). **This
scheme has only ever been exercised on the two blit shaders** (a fullscreen-triangle
VS/PS pair with one texture + one sampler, no constant buffers beyond the built-in
`SV_Position`/`TEXCOORD` interpolants) plus a validated-but-unconsumed selftest against
two real r3 shaders (`vk_shadercompile_test_r3()`: `editor.vs` and
`effects_sun.ps` compile to SPIR-V successfully, per the 2026-06-22 doc, but nothing
downstream ever creates a `VkShaderModule` from that output or builds a pipeline
around it).

**Real gaps, not yet exercised at all:**
- **Constant table extraction**: today's D3D11 path uses `D3DReflect` to parse cbuffer
  layouts into the engine's `R_constant_table` (`r4.cpp` `create_shader`, confirmed
  current-session, §1 table). SPIR-V has no `D3DReflect` equivalent — needs SPIR-V
  reflection (DXC's own reflection API, or `spirv-cross`, per the older doc's §"Gaps" —
  neither is wired up anywhere in the codebase yet). This is required before a single
  real engine shader (beyond the trivial blit pair) can have its constants bound
  correctly under VK.
- **Vertex input layout**: D3D11 path uses `D3DGetInputSignatureBlob` +
  `_CreateInputSignature` (deduplicated input-layout cache, `dx10ResourceManager_
  Resources.cpp`). VK needs `VkVertexInputBindingDescription`/
  `VkVertexInputAttributeDescription` built from either SPIR-V reflection or the
  engine's own existing vertex-format tables (`FVF`/`D3DVERTEXELEMENT9`-based
  declarations already used to describe every mesh's layout, e.g. `FVisual::Load`) —
  the latter is very likely the lower-risk source, since the engine already has this
  data in an engine-native form and doesn't need round-tripping through shader
  reflection at all.
- **Descriptor set layout generation**: the `-fvk-*-shift` scheme puts everything in
  one descriptor set (set 0) split by binding-number ranges. At real engine shader
  scale (many textures, many samplers, multiple cbuffers per shader) this needs a
  systematic `VkDescriptorSetLayout` builder driven by the same reflection data above,
  not the ad-hoc two-binding layout hand-written for the blit pipeline
  (`vkBlitPipeline.cpp`'s `binds[2]` — fine for one texture, does not generalize).
- **Shader permutations**: `shader_compile`'s ~20 `D3D_SHADER_MACRO` defines
  (SMAP_size, SSAO type, SMAA quality, ssfx params, etc. — `r4.cpp` current lines,
  confirmed unchanged this session) already work identically for DXC (`-D` flag
  mapping exists in `vk_compile_hlsl_to_spirv`) — **this part is not a gap**, already
  proven by the selftest. The gap is entirely downstream of "produces SPIR-V bytes,"
  in reflection/layout/pipeline construction.

**Conclusion**: the DXC toolchain itself is solid and low-risk (validated twice now,
2026-06-22 and implicitly this session by its continued presence). The real E0.1 work
is the SPIR-V reflection → descriptor-layout → pipeline-cache chain, none of which
exists. Budget this as the single largest E0.1 task, consistent with the older plan's
own framing, but recognize the DXC compile step itself is close to done.

---

## 4. Render target management, render passes, and the dynamic-rendering decision

**Resource management**: D3D11 creates dozens of ad-hoc `ID3D11Texture2D`+RTV+SRV
triples per-purpose (`CRenderTarget` in `r4_rendertarget.cpp` — G-buffer, shadow maps,
SSAO, bloom chain, etc., ~30+ distinct render targets). **No generalized VK
render-target creation helper exists** — `vkAllocator.cpp`'s `vmaCreateImage` is a thin
raw wrapper (image + allocation only, no image view, no format/usage-flag policy, no
render-target-vs-sampled-texture distinction). Building a `CreateRenderTarget2D(width,
height, format, usage_flags) -> {VkImage, VkImageView, VmaAllocation}` helper — mirroring
what `CRenderTarget`'s `.create()` calls already do conceptually for D3D11 — is
necessary infrastructure before any phase can be migrated, and is cheap/mechanical
(category (a) from the gap-inventory framing) once the VMA wrapper is extended.

**Render pass / pipeline architecture — recommend bumping the Vulkan target to 1.3.**
Current target is `VK_API_VERSION_1_1` (`vkAllocator.cpp:11`, `vkHW.cpp` `appInfo.
apiVersion`) with no `VK_KHR_dynamic_rendering` extension and no descriptor-indexing
feature requested. Given the phase count this backend must eventually support (~27
R4 deferred phases + shared phases, per `ZONE_RENDER_REQUIREMENTS.md`'s 69-phase
catalog, reduced by the E0.0 spec's dead-weight findings), building classic
`VkRenderPass`+`VkFramebuffer` objects for every phase/RT-combination is a large,
error-prone amount of bookkeeping (subpass compatibility rules, framebuffer
recreation on every resize) that `VK_KHR_dynamic_rendering` (core in Vulkan 1.3,
universally supported on hardware/drivers this project would ever target — released
2022, all vendors have shipped conformant 1.3 drivers for years) eliminates entirely:
render targets are bound directly at `vkCmdBeginRendering` time with no
precompiled-object indirection. **Recommendation: bump `apiVersion` to
`VK_API_VERSION_1_3` and use dynamic rendering for every phase from the start** — this
is a small, mechanical change to `vk_create_instance`/`vk_create_device` (no device
features currently requested would regress; add `VkPhysicalDeviceVulkan13Features.
dynamicRendering = VK_TRUE` to the `pNext` chain) with a large simplification payoff
for every subsequent phase-migration task. Doing this now, before any phase work
starts, avoids retrofitting 20+ already-migrated phases off classic render passes
later.

**Descriptor indexing** (bindless): not requested at all today. Per
`SURVEY_21_gpu_driven_rendering.md`'s E1.2 findings, bindless textures are explicitly
named as the eventual unlock for collapsing the texture dimension of GPU-driven
rendering's state-bucket key — also a Vulkan 1.2-core feature
(`VkPhysicalDeviceDescriptorIndexingFeatures`, promoted to 1.3 core alongside dynamic
rendering). **Recommend requesting this now too** (`shaderSampledImageArrayNonUniform
Indexing`, `descriptorBindingPartiallyBound`, `runtimeDescriptorArray` at minimum) even
though E0.1/E0.2 won't use it yet — it costs nothing to enable at device-creation time
and directly serves the already-planned E1.2 follow-on work, avoiding a second
device-recreation-affecting change later.

---

## 5. Threading — the actual E0 justification

The roadmap's stated E0 acceptance criterion is measured CPU reclaim from threaded
command submission — this is the entire reason Vulkan was chosen over DX12
(`ZONE_ENGINE_ROADMAP.md` §"Phase E0"). **Current state: zero threading
infrastructure.** `VkFrameResources` (`vkFrame.h`) has exactly one `VkCommandPool` +
one primary `VkCommandBuffer` per frame-in-flight (2 total, one being recorded while
the other is in-flight on the GPU) — a textbook single-threaded double-buffered
pattern, with no secondary command buffers and no per-thread pools anywhere.

**Recommendation**: per-thread command pools (VK command pools are not
thread-safe for concurrent recording — each recording thread needs its own pool),
recording **secondary command buffers** for independent phases (the natural split:
shadow-map passes, G-buffer/scene fill, and post-process chain each have no
data dependency on each other mid-frame *within* their own phase, though the overall
frame does have phase-to-phase ordering dependencies via render-target barriers) which
get executed into one primary command buffer via `vkCmdExecuteCommands`, then
submitted once per frame as today. This is the standard VK multi-threaded-recording
pattern and requires no architectural surprises beyond what's already researched here
— but it is **meaningless to build before phases are actually migrated to native VK
draws**, since D3D11 (the current renderer for all 69 phases) has its own separate
single-threaded immediate-context constraint that VK threading can't route around.
**Sequencing implication**: threading is correctly the LAST E0 phase (matches the
older plan's E0.3 placement) — it only pays off once enough phases are VK-native that
there's real parallel work to record, and measuring "CPU reclaim vs DX12" before that
point would show no signal (or negative signal, from the added complexity) since nothing
would actually be parallelized yet.

---

## 6. Gap-inventory categorization (per the coordinator's framing)

- **(a) Trivial/mechanical** (D3D11 setter → obvious VK call, no design work): swapchain
  present, image layout transitions, viewport/scissor (`vkCmdSetViewport`/
  `vkCmdSetScissor` — these remain dynamic state even under a baked-pipeline model),
  vertex/index buffer binding (`vkCmdBindVertexBuffers`/`vkCmdBindIndexBuffer` once
  `VkBuffer` creation exists via a VMA wrapper extension), clear values, barriers
  between phases (once the phase graph's RT read/write dependencies are enumerated —
  not yet done, but mechanical once done).
- **(b) Needs real design work** (D3D11 concept with no 1:1 VK equivalent): the entire
  `CBackend` state-setter surface → pipeline-cache-keyed-on-`SPass` redesign (§2);
  constant-table reflection (SPIR-V reflection vs `D3DReflect`, §3); descriptor set
  layout generation at real-shader scale (§3); the shader-compile dual-path requirement
  (§1) — none of these have a mechanical translation, all need genuine design.
- **(c) Blocked on infrastructure that doesn't exist yet**: bindless descriptor
  indexing (§4 — recommend enabling the device feature now even if unused until later);
  a real VK pipeline-state-object cache (the `SPass`-keyed design in §2 IS this
  infrastructure — building it is the E0.1 deliverable, not a prerequisite for
  something else); a generalized render-target creation helper (§4, cheap once
  started, currently doesn't exist at all); multi-threaded command recording (§5,
  correctly deferred).

---

## 7. Phased plan

Each phase has a concrete, testable acceptance criterion — not "it compiles." Trees
follow §1's corrected sequencing (no global shader-compile flip until multiple phases
already work natively).

### Phase 0 — Vulkan target bump + RT helper (foundation, no visible change)
- Bump `apiVersion` to `VK_API_VERSION_1_3`, request `dynamicRendering` +
  descriptor-indexing features (§4). **Acceptance**: game still boots and plays
  identically (this is a device-capability request, changes nothing observable) —
  confirms the driver/hardware actually supports 1.3 (should, per §4's reasoning, but
  verify on the actual dev machine before building anything on top).
- Build the generalized VK render-target creation helper (`VkImage`+`VkImageView`+
  `VmaAllocation`, format/usage-flag parameterized) extending `vkAllocator.cpp`.
  **Acceptance**: unit-testable in isolation — create/destroy a handful of RT
  configurations matching real engine RT formats (R8G8B8A8, R16G16B16A16F, D24S8) and
  confirm no validation-layer errors (enable `VK_LAYER_KHRONOS_validation` for this
  entire plan's development — not currently enabled anywhere in `vk_create_instance`,
  worth adding immediately as a debug-build-only instance layer).

### Phase 1 — SPIR-V reflection + one working native shader, disconnected from gameplay
- Wire SPIR-V reflection (DXC reflection API or spirv-cross — pick one, DXC's own
  reflection avoids a new external dependency since DXC is already linked) to extract
  cbuffer layout + descriptor bindings from a compiled SPIR-V blob.
- Build `VkDescriptorSetLayout` + `VkPipelineLayout` construction from that reflection
  data.
- Take ONE real, already-DXC-validated engine shader (`effects_sun.ps` per the
  2026-06-22 selftest, or something even simpler — a single-texture combine/luminance
  shader per the E0.0 spec's confirmed-live list) and get it through the full chain:
  compile → reflect → layout → `VkShaderModule` → `VkPipeline` (using dynamic
  rendering from Phase 0, targeting an offscreen test RT from Phase 0's helper) →
  `vkCmdDraw` a fullscreen triangle → inspect the output RT's contents (readback +
  dump to disk, same technique this session used for the D3D11 render-target
  diagnostic dumps during the black-screen investigation).
  **Acceptance**: the native-VK-rendered output pixel-matches (or is visibly correct
  against) the same shader's D3D11-rendered output for a static test input. This is
  the "first native VK phase" milestone the older plan named but scoped as
  "implement the simplest fullscreen-quad phase" without the crucial reflection
  groundwork called out explicitly — that groundwork is what actually makes this
  achievable rather than another blind attempt at the shader hook.

### Phase 2 — First real phase migrated end-to-end, D3D11 untouched elsewhere
- Pick ONE simple, already-confirmed-live, no-dependencies phase from the E0.0 spec
  (candidates: `luminance` — unconditional, simple single-pass tonemap-adaptation
  read; or `combine`'s final tonemap step) and make IT (only it) run via the Phase 1
  pipeline instead of D3D11, reading from the same D3D11-populated G-buffer via the
  existing keyed-mutex interop (extend the interop to import whichever additional RT
  this phase reads, following the same pattern `VKSetupInterop` already uses for the
  offline color RT).
- **Per-shader dual-path**: `shader_compile` gains a per-call (not global) selector —
  this specific phase's shader compiles to SPIR-V via the Phase 1 chain; every other
  shader in the engine keeps compiling to DXBC exactly as today, unchanged. This is
  the concrete fix for §1's finding.
  **Acceptance**: visually verify this ONE phase's output is correct in actual
  gameplay with everything else still D3D11-rendered — the interop boundary (D3D11
  writes the phase's input, VK reads it, VK's output must be visible to whatever
  D3D11 phase runs next) is the real risk here, test it explicitly with a diagnostic
  RT dump on both sides of the boundary, mirroring this session's black-screen
  diagnostic method.

### Phase 3 — Progressive phase migration (post-process outward to G-buffer/shadows)
Follow the older plan's priority order (still sound), but **filtered through the E0.0
spec's confirmed-dead list** — do not schedule DOF, HDAO, HDR10 bloom/flare, or any
SSFX-suite phase, all confirmed dead weight:
1. Post-process: combine, lut, remaining bloom (standard path only, not HDR10/SSFX),
   sunshafts.
2. AA: SMAA (confirmed live, §2L of the E0.0 spec).
3. AO: SSAO/blur path only (confirmed live) — HDAO explicitly excluded (confirmed dead).
4. World effects: the non-SSFX rain path (bucket-4/uncertain in the E0.0 spec — resolve
   its repro step, per that spec's §7, before or during scheduling this).
5. Shadow maps: smap_D, smap_S.
6. Lighting accumulation: accum_direct/point/spot/reflected, vol_accumulator.
7. Scene/G-buffer fill: scene_prepare/begin/end — last, because it's the phase every
   other phase depends on and has the largest shader permutation surface (every
   material blend type in the game, per `SURVEY_21`'s dsgraph findings).

Each phase migration follows Phase 2's template (dual-path shader compile for that
phase only, interop-boundary verification, visual acceptance test). **Do not attempt
the global shader-compile flip until scene/G-buffer fill itself is migrated** — at
that point D3D11 involvement should be at or near zero and the flip becomes safe
(nothing left depending on the DXBC path). This is the concrete fix for the exact
regression this session already hit once.

### Phase 4 — Threading (§5)
Only after enough phases are VK-native for parallel recording to matter. Per-thread
command pools + secondary command buffers for independent phases (shadow maps /
G-buffer / post-process as the natural three-way split), executed into one primary
buffer, submitted once per frame. **Acceptance**: the roadmap's actual measured
criterion — CPU-profile the Rostok run, VK vs DX12, confirm real reclaim.

### Phase 5 — Cutover
DX12 (`R5`) becomes legacy/fallback per the roadmap's stated exit criterion. Remove
the D3D11 hybrid interop entirely once every phase is natively VK (this also removes
an entire class of bug this session spent significant time on — the keyed-mutex/
resolution-mismatch/`Device.dwWidth`-vs-`HW.m_RenderWidth` desync issues that only
exist because of the split-resolution D3D11/VK boundary).

---

## 8. Risk register

1. **Constant/texture binding model mismatch at scale** (highest-confidence risk,
   flagged in §3): the `-fvk-*-shift` scheme is proven only for a two-binding trivial
   shader. Real engine shaders have many more textures/samplers/cbuffers per shader;
   whether the flat binding-space-shift scheme holds up without collisions at that
   scale is unverified. Mitigate: Phase 1's single-shader validation should
   deliberately pick a shader with multiple textures/cbuffers, not the simplest
   possible one, specifically to surface this risk early.
2. **The shader-compile regression happening again** (already happened once this
   session) if phase migration doesn't strictly maintain the dual-path discipline
   from §1/Phase 2. Mitigate: the per-shader (not global) compile-path selector is
   the structural fix; code review any future shader-compile change against "does
   this affect shaders NOT yet migrated" before merging.
3. **MSAA handling**: `RImplementation.o.dx10_msaa`-gated code paths exist throughout
   the D3D11 phases (multiple `#if`/runtime-flag branches seen this session in
   `r4_rendertarget.cpp`, `dx11HDAOCSBlender.cpp`, etc.) — not audited in this plan.
   VK's MSAA resolve model (explicit resolve attachments under dynamic rendering,
   `pResolveAttachments` in `VkRenderingAttachmentInfo`) differs from D3D11's
   implicit resolve-on-bind in places. Needs its own investigation pass before
   scheduling any MSAA-dependent phase (check the E0.0 spec / shipped config for
   whether MSAA is even on by default in this fork before spending effort — not
   checked in this plan).
4. **FSR2 VK integration's render-target ownership assumptions**: `VKCreateFsr2`/
   `VKFsr2Dispatch` (`vkHW.cpp`) currently assume the interop's offline D3D11 RT is
   the FSR2 input — once phases start rendering natively into VK-owned RTs instead of
   the D3D11 offline RT, FSR2's input plumbing needs updating to point at whichever
   RT is now authoritative for color/depth/motion-vectors. Do this update
   incrementally as each relevant phase migrates (color RT ownership changes at
   Phase 2/3's post-process migration; depth/MV ownership changes only once
   scene/G-buffer fill migrates, Phase 3 step 7) — do not defer it to a single big
   FSR2 rewrite at the end.
5. **HDR10 path format-forcing assumptions**: this session's `rt_secondVP`/
   `rt_ui_pda` fix forces R8G8B8A8 under VK regardless of the `dx11_hdr10` cvar
   (§1 of `E0_0_RENDER_REQUIREMENTS_SPEC.md` confirms HDR10 is confirmed-dead by
   default anyway — low risk in practice, but if HDR10 is ever revisited, this
   format-forcing code needs to be found and reconciled with whatever native-VK RT
   creation replaces it).
6. **Validation layers not currently enabled** (confirmed via `vk_create_instance`
   read this session) — enable `VK_LAYER_KHRONOS_validation` for all E0.1+
   development immediately (Phase 0). Building pipeline/descriptor/render-pass
   infrastructure without validation-layer feedback is the highest-effort way to
   debug this class of work; this is a near-zero-cost mitigation for nearly every
   other risk on this list.
7. **Shelved scope-rendering bug** (memory `scope-render-bug-shelved.md`, this
   session): unrelated to VK migration directly, but the "3D Shader Scopes" system
   (`scope_3dss*`/`models_scope*` family, confirmed MUST-support per the E0.0 spec and
   explicitly named in `ZONE_RENDER_REQUIREMENTS.md`'s own acceptance criteria) has an
   unresolved rendering bug in the CURRENT D3D11 hybrid. Migrating this phase to
   native VK (Phase 3, scene/G-buffer-adjacent) will need that bug either fixed first
   or very deliberately NOT conflated with migration-introduced bugs — reproduce and
   confirm the bug's behavior on the D3D11 path before migrating, so any post-migration
   difference is attributable to the migration, not inherited confusion.
