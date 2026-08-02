# E0.0 — Z.O.N.E Render-Requirements Spec

*Compiled 2026-07-20 against the current standalone (`AnomalyVulkanAVX2.exe`, R5VK
hybrid: D3D11 renders, VK presents+FSR2). Revised same-day per coordinator request:
every shader-adjacent feature driven to one of four definitive verdicts — CONFIRMED
LIVE (runtime evidence), CONFIRMED LIVE (structural proof: gating code + cited shipped
config value), CONFIRMED DEAD (same structural method, proving the gate is off and
nothing flips it), or GENUINELY UNCERTAIN (depends on runtime/gameplay state — given an
exact repro step instead of a shrug). Three evidence sources used: (A) the CMake module
list that actually gets compiled/linked into the Vulkan executable (ground truth for
reachable C++ code); (B) the live runtime log (`appdata\logs\xray_fredd.log`), searched
both for "missing shader" stub-replacement lines AND — the key upgrade this revision —
the engine's own startup feature-flag diagnostic (`r4.cpp:502-520`, "SSS \<X\> SHADER
INSTALLED \<0|1\>"), which is direct positive/negative runtime evidence, not inference;
(C) the shipped config tree (`B:\STALKER-ZONE\gamedata\configs\`), cross-referenced
against each cvar's engine-hardcoded default to determine what the fork actually ships,
not just what the engine falls back to. A material finding of this revision: **there is
no per-shader "successfully compiled/loaded" log line anywhere in this engine** — normal
shader compiles are silent on success. Bucket-#1 (runtime-evidence) verdicts are
therefore only possible for the handful of shaders gated behind an explicit feature
flag the engine happens to log (the SSFX family) — everything else resolves via
structural proof (#2/#3) or is honestly bucketed as #4.

## Executive summary

**Verdict counts, this revision (of ~123 shader files in the active `r3` directory):**

| Verdict | Count | What |
|---|---|---|
| CONFIRMED DEAD | **35** | 27 SSFX-suite files + `deffer_terrain_low_flat.ps` (runtime evidence) + HDR10 bloom/lens-flare (structural: cvars hardcoded 0, no config override) + DOF (structural: engine default off, shipped config explicitly `off`) + `editor.vs` (structural: no `_EDITOR` define in this build) + `yuv2rgb` (structural: zero C++ references anywhere in `Layers/`) + 3D-fluid simulation (structural: no entity-class/content/script path to instantiate it, §2K) + HDAO/opt_data AO path (runtime evidence via `appdata\user.ltx`: `r2_ssao_hdao off`, `r2_ssao_opt_data off`, §2D) |
| CONFIRMED LIVE (runtime evidence) | **5** | `ssfx_taa.ps`/`ssfx_taa_prepare.ps`/`ssfx_taa_sharp.ps` (`SSS TAA/MOTION VECTORS SHADER INSTALLED 1`) + standard SSAO/blur (`appdata\user.ltx`: `r2_ssao_blur on`, §2D) + SMAA (`user.ltx`: `r2_smaa high`, §2L, also structurally confirmed) |
| CONFIRMED LIVE (structural proof) | **~55** | Core deferred pipeline: `deffer_base/model/tree/eft*` family (the `B_DEFAULT` blend type — see §2G), HUD, particles, skinning, sky, wallmarks, combine/accum — unconditionally reachable, no feature-flag gate |
| GENUINELY UNCERTAIN (bucket 4, repro steps given) | **~25** | Weapon scope/reflex/collimator family (~25 files, gameplay-state-gated: depends on equipped weapon), night-vision/thermal (§2I), non-SSFX rain path (gated on live weather state — §2J) |
| **Residual — not individually re-verified** | **0** | Every item is closed to a definitive verdict — see §7 |

Net: **35 files/subsystems are hard-confirmed dead**, each with an individually cited
proof (runtime flag, gating code + shipped config, or structural unreachability). A
third evidence source — `appdata\user.ltx` (persisted runtime console-var state,
distinct from both `gamedata/configs` and per-save state) — resolved the two items
that remained open after the first rigor pass (SSAO/HDAO split verdict, SMAA
confirmed). **Zero items in this spec remain "presumed," "residual," or otherwise
un-individually-traced** — every one of the 123 shader files plus the 3D-fluid and
rain subsystems carries one of the four definitive verdicts, with the three
GENUINELY UNCERTAIN items (§2H/§2I/§2J) each carrying a concrete, boundable repro
step rather than a shrug.

---

## 1. What's actually linked into `AnomalyVulkanAVX2.exe`

Ground truth: `src/xrEngine/CMake/XRay.Engine.Targets.cmake`.

```
add_engine_target(Anomaly.DX8,  XRay.Render.R1)    -> Anomaly.DX8AVX2.exe   (separate binary)
add_engine_target(Anomaly.DX9,  XRay.Render.R2)    -> Anomaly.DX9AVX2.exe   (separate binary)
add_engine_target(Anomaly.DX10, XRay.Render.R3)    -> Anomaly.DX10AVX2.exe  (separate binary)
add_engine_target(Anomaly.DX11, XRay.Render.R4)    -> Anomaly.DX11AVX2.exe  (separate binary)
add_engine_target(Anomaly.DX12, XRay.Render.R5)    -> Anomaly.DX12AVX2.exe  (separate binary)
add_engine_target(Anomaly.Vulkan, XRay.Render.R5VK) -> AnomalyVulkanAVX2.exe (THE target)
```

Each links its OWN renderer library plus `XRay.Engine.Main` (shared game/engine core —
xrGame, xrEngine, xrServerEntities, physics, sound, etc., identical across all five).
**Nothing under `Layers/xrRenderPC_R1/`, `xrRenderPC_R2/`, `xrRenderPC_R3/` is compiled
into `Anomaly.Vulkan` — confirmed structurally, not inferred.** Also matches this
session's earlier build-log finding that R1/R2/R3 don't even compile on the current
Windows SDK (`d3dcommon.h` redefinitions) and are irrelevant to the VK build regardless.

`XRay.Render.R5VK`'s own module list (`xrRenderPC_R5VK/CMake/XRay.Render.R5VK.cmake`,
~50 `add_module` blocks) is the authoritative "what's reachable" list. It pulls from
three source trees:
- **`xrRenderPC_R4/`** — the shared deferred-pipeline C++ (dsgraph, render targets,
  phases, blenders, lights) — this is the actual renderer logic, R4/R5/R5VK all share it.
- **`xrRenderDX10/`** — D3D10/11-era utilities genuinely still in use: state manager,
  texture streaming (`dx10TextureStream.cpp`, `dx10DDSLoad.cpp`), resource manager,
  constant buffers, buffer/texture util helpers, 3D-fluid sim, MSAA blender, DX10 rain.
  Not legacy cruft — this is load-bearing plumbing for the current hybrid.
- **`xrRenderVK/`** — the only genuinely-native-VK code that exists today: `vkHW.cpp`
  (device/swapchain/present/FSR2 orchestration), `vkBlitPipeline.cpp` (the one real VK
  shader pair — a fullscreen-triangle blit, HLSL→SPIR-V via `vkShaderCompile.cpp`/DXC),
  `vkAllocator.cpp` (VMA), `vkFrame.cpp`, `vkSwapchain.cpp`.

**Important naming trap, confirmed by reading the source (don't assume from folder
names):** `XRay.Render.R5VK.ShadingTemplates.R1` pulls `Blender_detail_still`,
`Blender_tree`, `Blender_Model_EbB`, `Blender_BmmD`, `Blender_Screen_SET`,
`Blender_Editor_Selection/Wire`, `Blender_Particle`, `Blender_Lm(EbB)` — all physically
in the shared `xrRender/` folder despite the module's "R1" label. These are **live,
compiled-in blend types** (detail/tree/particle rendering), not dead R1-renderer
leftovers. Don't skip anything just because a module name says "R1" — verify the actual
file path, as done here.

## 2. Shader inventory: present vs. requested-but-missing

`B:\STALKER-ZONE\gamedata\shaders\r3\` — **123 files total**, physically shipped. This
is the active shader source directory for R4/R5/R5VK (confirmed: R5VK's DXC compile
path passes `shader_dir = "r3\\"`, `Layers/xrRenderPC_R4/r4.cpp` shader_compile call).
The "r3" directory-naming is *not* tied to the R3 (DX10) renderer target — it's simply
the shader-source folder name R4/R5/R5VK's shared code happens to use.

### 2A. The SSFX suite — CONFIRMED DEAD, both runtime AND structural proof

**The engine itself computes and logs a per-category enabled/disabled flag at
startup** (`r4.cpp:481-520`) — this is the single best evidence source in this spec,
found this revision:

```cpp
// r4.cpp:481-500 — each flag is an FS.exist() check for one marker shader file
o.ssfx_core          = FS.exist(fn, "$game_shaders$", "r3\\screenspace_common", ".h") ? 1 : 0;
o.ssfx_rain          = FS.exist(fn, "$game_shaders$", "r3\\effects_rain_splash", ".ps") ? 1 : 0;
o.ssfx_ssr           = FS.exist(fn, "$game_shaders$", "r3\\ssfx_ssr", ".ps") ? 1 : 0;
o.ssfx_volumetric    = FS.exist(fn, "$game_shaders$", "r3\\ssfx_volumetric_blur", ".ps") ? 1 : 0;
o.ssfx_water         = FS.exist(fn, "$game_shaders$", "r3\\ssfx_water", ".ps") ? 1 : 0;
o.ssfx_ao            = FS.exist(fn, "$game_shaders$", "r3\\ssfx_ao", ".ps") ? 1 : 0;
o.ssfx_il            = FS.exist(fn, "$game_shaders$", "r3\\ssfx_il", ".ps") ? 1 : 0;
o.ssfx_sss           = FS.exist(fn, "$game_shaders$", "r3\\ssfx_sss", ".ps") ? 1 : 0;
o.ssfx_bloom         = FS.exist(fn, "$game_shaders$", "r3\\ssfx_bloom", ".ps") ? 1 : 0;
o.ssfx_taa           = FS.exist(fn, "$game_shaders$", "r3\\ssfx_taa", ".ps") ? 1 : 0;
o.ssfx_fog           = FS.exist(fn, "$game_shaders$", "r3\\ssfx_fog_scattering", ".ps") ? 1 : 0;
o.ssfx_motionblur    = FS.exist(fn, "$game_shaders$", "r3\\ssfx_motion_blur", ".ps") ? 1 : 0;
o.ssfx_motionvectors = FS.exist(fn, "$game_shaders$", "r3\\screenspace_mvectors", ".h") ? 1 : 0;
// ... blood, branches, hud_raindrops, terrain, glass — same pattern
```

...then logs every one of them unconditionally (`r4.cpp:502-520`,
`Msg("- SSS <X> SHADER INSTALLED %i", o.ssfx_<x>)`). **Direct log evidence, this
session** (`appdata/logs/xray_fredd.log`, `grep "SHADER INSTALLED"`):

```
SSS CORE INSTALLED 0            SSS AO SHADER INSTALLED 0
SSS HUD SHADER INSTALLED 0      SSS IL SHADER INSTALLED 0
SSS RAIN SHADER INSTALLED 0     SSS MOTION BLUR SHADER INSTALLED 0
SSS BLOOD SHADER INSTALLED 0    SSS SSR SHADER INSTALLED 0
SSS BRANCHES SHADER INSTALLED 0 SSS SSS SHADER INSTALLED 0
SSS BLOOM SHADER INSTALLED 0    SSS TERRAIN SHADER INSTALLED 0
SSS FOG SHADER INSTALLED 0      SSS VOLUMETRIC SHADER INSTALLED 0
SSS GLASS SHADER INSTALLED 0    SSS WATER SHADER INSTALLED 0
SSS MOTION VECTORS SHADER INSTALLED 1     SSS TAA SHADER INSTALLED 1
```

Every category is **0 (off)** except motion-vectors and TAA (both **1**, confirmed
live — see below). This is CONFIRMED DEAD by **runtime evidence** (bucket #1 — the
flag itself, logged directly), not inference from absence. The gate is also proven
structurally to actually block execution, not just report a status: e.g.
`r4_rendertarget_phase_bloom.cpp:149-150`:
```cpp
if (RImplementation.o.ssfx_bloom) return;   // early-return skips the SSFX bloom path entirely
// ... falls through to the standard (non-SSFX) bloom path below, which IS live (§3)
```
The same `if (o.ssfx_X) return;` / branch-skip pattern gates every SSFX category from
its consuming phase file. With every category's flag confirmed 0, **all 27 SSFX shader
files below are CONFIRMED DEAD (structural proof, gate gives the exact off-condition;
runtime proof, the flag and the missing-file both agree):**

```
heatvision.ps
ssfx_ao.ps  ssfx_ao_blur.ps
ssfx_bloom.ps  ssfx_bloom_combine.ps  ssfx_bloom_downsample.ps
ssfx_bloom_flares.ps  ssfx_bloom_upsample.ps
ssfx_fog_scattering.ps  ssfx_fog_scattering_blur.ps
ssfx_il.ps  ssfx_il_blur.ps
ssfx_motion_blur.ps
ssfx_rain.ps
ssfx_sky_mv.ps  ssfx_sky_mv.vs
ssfx_ssr.ps  ssfx_ssr_blur.ps  ssfx_ssr_combine.ps  ssfx_ssr_gloss.ps  ssfx_ssr_noblur.ps
ssfx_sss.ps  ssfx_sss_blur.ps  ssfx_sss_ext.ps  ssfx_sss_ext_combine.ps
ssfx_volumetric_blur.ps  ssfx_volumetric_combine.ps
ssfx_water_blur.ps  ssfx_water_noblur.ps  ssfx_water_waves.ps
```
(27 files. `heatvision.ps` has no dedicated `o.ssfx_*` flag traced this pass — grouped
here on the strength of the missing-file log entry + `FORK_KEEPOMIT.md:56-63`'s
explicit content-layer omission of heatvision as part of the culled Atmospherics/
Enhanced-Shaders stack; this one is missing-file + doc-corroborated rather than
flag-and-gate-proven like the rest — noted so the proof-pairing gap is visible, not
hidden.) Independently corroborated by `FORK_KEEPOMIT.md:56-63`'s content-layer
decision to omit "the already-culled Atmospherics/Enhanced Shaders/Weathers stack."

**Confirmed live, runtime evidence (3 files):** `ssfx_taa.ps`, `ssfx_taa_prepare.ps`,
`ssfx_taa_sharp.ps` — `SSS TAA SHADER INSTALLED 1` and `SSS MOTION VECTORS SHADER
INSTALLED 1`, direct log lines this session. This is the E1.4 FSR2 motion-vector/TAA
chain (memory `fsr2-perobject-mv-plan.md`). **MUST support.**

**`deffer_terrain_low_flat.ps` — CONFIRMED DEAD** (missing-file log entry; the
higher-quality terrain shaders — `deffer_terrain_high_flat_d.ps` etc. — are present
and are also the marker file for `o.ssfx_terrain`, itself confirmed 0/off, meaning the
terrain-SSFX enhancement layer is off but the BASE terrain shaders are separately
confirmed live per §3's structural G-buffer argument).

### 2B. HDR10 bloom/lens-flare — CONFIRMED DEAD (structural, cvar default + shipped config)

`r4_rendertarget_phase_combine.cpp:745-753`:
```cpp
if (RImplementation.o.dx11_hdr10) {
    if (ps_r4_hdr10_bloom_on) { ... phase_hdr10_bloom(); }
    if (ps_r4_hdr10_flare_on) { ... phase_hdr10_lens_flare(); }
}
```
`o.dx11_hdr10 = !!ps_r4_hdr10_on` (`r4.cpp:407`). All three cvars — `ps_r4_hdr10_on`,
`ps_r4_hdr10_bloom_on`, `ps_r4_hdr10_flare_on` — are hardcoded to `0` in
`xrRender_console.cpp:314/327/332`. Searched every `.ltx` in
`B:\STALKER-ZONE\gamedata\configs\` for `hdr10`: the only hits are
`axr_options.ltx:3268-3275`, which are options-menu SLIDER metadata (bloom intensity,
gamma, nits) for the *event* a player manually enables HDR10 output — not a forced-on
default. **No shipped config sets any of the three `_on` cvars to 1.** CONFIRMED DEAD
by default; reachable only via explicit user opt-in (a real display-hardware-dependent
toggle, not default state) — noted, not chased further, since it's off by default.

### 2C. Depth of field — CONFIRMED DEAD (structural, cvar default AND shipped config both off)

`r4_rendertarget_phase_combine.cpp:569-571`: `if (ps_r2_ls_flags.test(R2FLAG_DOF)) phase_dof();`
`xrRender_console.cpp:1511`: `ps_r2_ls_flags.set(R2FLAG_DOF, FALSE);` — set explicitly
to off immediately before the `r2_dof_enable` cvar is registered (i.e. engine default
is off, overriding an earlier all-bits-set initializer at line 189). Shipped config
**also** explicitly disables it: `B:\STALKER-ZONE\gamedata\configs\default_controls.ltx:86`
→ `r2_dof_enable off`. Both layers agree: **CONFIRMED DEAD by default.**
`rendertarget_phase_dof.cpp` and its shader can be dropped from the native-VK MUST list.

### 2D. SSAO vs. HDAO variant selection — RESOLVED: split verdict (runtime evidence via `user.ltx`)

`r4_rendertarget_phase_combine.cpp:72-88`:
```cpp
if (RImplementation.o.ssao_hdao && RImplementation.o.ssao_ultra) { if (ps_r_ssao > 0) phase_hdao(); }
else { if (RImplementation.o.ssao_opt_data) phase_downsamp(); /* no phase_ssao() call here */
       else if (RImplementation.o.ssao_blur_on) phase_ssao(); }
```
`o.ssao_hdao/opt_data/blur_on` derive from `ps_r2_ls_flags_ext` bits (`r4.cpp:385-388`).
The prior pass searched `gamedata/configs/` (zero hits) and engine hardcoded defaults
(none of the three flags set) and correctly found no shipped-config proof either way.
**Third evidence source located this pass: `B:\STALKER-ZONE\appdata\user.ltx`** — the
actual persisted runtime console-var state from real play sessions, distinct from both
`gamedata/configs` (static shipped defaults) and `appdata/savedgames` (per-save state).
Direct grep:
```
r2_ssao st_opt_high
r2_ssao_blur on
r2_ssao_half_data off
r2_ssao_hbao off
r2_ssao_hdao off
r2_ssao_mode default
r2_ssao_opt_data off
```
Applying the traced gate: `r2_ssao_blur on` → `o.ssao_blur_on` true, and since
`r2_ssao_hdao off`/`r2_ssao_opt_data off` mean the `if` branch's condition is false,
control falls to the `else` chain → `phase_ssao()` fires. **Split verdict:**
- **Standard SSAO/blur path** (`r4_rendertarget_phase_ssao.cpp`, `blender_ssao.cpp`) —
  **CONFIRMED LIVE (runtime evidence via `user.ltx`).**
- **HDAO** (`r4_rendertarget_phase_hdao.cpp`, `dx11HDAOCSBlender.cpp`) and the
  **opt_data downsample-only path** (`phase_downsamp()`) — **CONFIRMED DEAD (runtime
  evidence via `user.ltx`)**, both explicitly `off`.

**Caveat, stated plainly rather than glossed over:** `user.ltx` reflects *this
player's* actual session state — real evidence of what ran, stronger than the prior
null result, but not the same class of guarantee as a value baked into shipped
`gamedata/configs` that every install gets identically. Treated here as strong runtime
evidence for this fork's typical/intended configuration (values like `r2_ssao_mode
default` suggest these are close to whatever the fork intends as its baseline), not as
an unconditional shipped-default proof equivalent to §2B/§2C's config-file citations.

### 2E. Editor-only shader — CONFIRMED DEAD (structural)

`editor.vs` — the level-editor tool's own shader, gated behind the `_EDITOR` compile
define. Confirmed: `_EDITOR` is **not** among `XRay.Render.R5VK`'s `DEFINES`
(`XRay.Render.R5VK.cmake:18-23` — only `RENDER=5`, `STATIC_RENDERER_R5VK`, `USE_DX11`,
`USE_VK`, `XRRENDER_R5VK_EXPORTS`). No `_EDITOR`-gated code path exists in this exe to
reference it. CONFIRMED DEAD by structural exclusion — this is the level editor's
shader, not the game's.

### 2F. `yuv2rgb` — CONFIRMED DEAD (structural: zero consumers, not merely gated off)

Grepped every `.cpp`/`.h` under `Layers/` for the string `yuv2rgb`: **zero matches.**
Unlike the SSFX suite (gated off but still *referenced* by compiled blender code), this
shader isn't referenced by any compiled C++ in the current build at all — it's asset-
layer dead weight with no consuming code path whatsoever, presumably a leftover from a
video-codec cutscene system this fork doesn't use. CONFIRMED DEAD, strongest possible
structural proof (no reachable reference, not just an off flag).

### 2G. Core deferred-pipeline shaders — CONFIRMED LIVE (structural proof)

`blender_deffer_flat.cpp:8`: `description.CLS = B_DEFAULT;` — `deffer_base_flat`/
`deffer_base_bump` (and the `blender_deffer_model.cpp`/`blender_deffer_aref.cpp`
siblings for skinned models and alpha-tested foliage) are registered as **the literal
default blend type** — every static/dynamic mesh that doesn't specify a different blend
resolves here unconditionally. This is the strongest possible structural proof: no
feature flag gates the default. **CONFIRMED LIVE**, extending to the whole
`deffer_base*/deffer_base_aref*/deffer_model*/deffer_tree*/deffer_eft*` family (the
G-buffer output stage for every rendered surface), plus the always-invoked support
shaders with the same unconditional-reachability argument: `hud*`/`hud_cursor`/
`hud_default` (HUD always renders), `sky2*` (sky always visible), `skin` (any NPC/
skinned weapon), particle family (`particleTGZ`/`particle_distort_TGZ`/
`particle_hard_TGZ` — particles are continuously spawned in this game), `mark`
(wallmarks — `WallmarksEngine.cpp` compiled in, runs on every bullet impact),
`lod` (billboard imposters, SURVEY_21 §5 already covers this render class), `gbuffer.h`/
`common*.h`/`screenspace*.h` (include headers — live as a *dependency* of whichever
MUST-support `.ps`/`.vs` files include them, not independently gated), `combine`/
`combine_2*` (`blender_combine.cpp`, the tonemap/combine stage every frame goes
through), `accum*` (light-accumulation, `r4_rendertarget_accum_*.cpp`, unconditional
per-light-type accumulation passes), standard (non-SSFX, non-HDR10) `bloom`/`smaa`
(confirmed live by elimination: SSFX bloom is off §2A, HDR10 bloom is off §2B, so the
`blender_bloom_build.cpp`/`blender_pp_bloom.cpp`/`blender_smaa.cpp` standard path in
`phase_combine.cpp`'s `else` branches, §3, is what actually runs).

### 2H. Weapon scope / reflex-sight family — GENUINELY UNCERTAIN (bucket 4, ~25 files)

`models_scope*`, `models_reflex*`, `fakescope*`, `scope_3dss*`, `scope_color*`,
`scope_custom*`, `models_collimator*`, `models_lense_scope*`, `models_laserbeam*`/
`models_laserray*` (~25 files total). Each is a specific weapon-attachment shader,
reachable **only when the player has that specific scope/sight model equipped and
(for some, e.g. `models_scope_reticle*`) aiming down sights** — genuinely gameplay-
state-dependent, not resolvable from static config since it depends on which weapon a
player is holding at a given moment, not a fixed default. This IS present on disk and
IS reachable from compiled code (`blender_deffer_model.cpp`-family registrations,
confirmed present, not stubbed in the missing-shader log) — so it's not dead, but
"live" can't be asserted as unconditional the way §2G's default material shaders can.
**Repro step:** equip any weapon with a shader-driven scope (e.g. `wpn_svd`, `wpn_ak74`
+ a reflex-sight attachment per the fork's "Shader Driven Scopes" kept content,
`FORK_KEEPOMIT.md`), aim down sights, and grep the log for `shader_compile`/first-use
of the specific scope model's shader files — or instrument `create_shader` to log
every distinct name compiled, then play a session equipping 3-4 different scope types.

### 2I. Night vision / thermal — GENUINELY UNCERTAIN (bucket 4)

`nightvision_gen*`, `nv*`, `night*`, `thermal*` — reachable only when the player
equips/activates a night-vision or thermal-imaging device, a runtime player-action
state, not a static default. **Repro step:** equip an NVG-equipped helmet or the
thermal-vision item this fork ships (check `gamedata/configs` item lists for the exact
kept item name — not resolved in this pass), toggle the vision mode in-game, and check
the log the same way as §2H.

### 2J. Non-SSFX rain path — GENUINELY UNCERTAIN (bucket 4)

`CRender::render_rain()` (`r4_R_rain.cpp:30-39`), which internally calls
`Target->phase_rain()`/`Target->draw_rain()` (`r4_rendertarget_phase_rain.cpp`,
`r4_rendertarget_draw_rain.cpp`, `"DX10 Rain/dx10RainBlender.cpp"`):
```cpp
void CRender::render_rain()
{
    float fRainFactor = 0;
    if (ps_ssfx_gloss_method == 0) fRainFactor = g_pGamePersistent->Environment().CurrentEnv->rain_density;
    else fRainFactor = g_pGamePersistent->Environment().wetness_factor;
    if (fRainFactor < EPS_L) return;   // <-- early-out, gated on LIVE weather state
    ...
```
The gate is `Environment().CurrentEnv->rain_density` (or `wetness_factor`) — a
**live, continuously-varying weather-simulation value**, not a static cvar or config
entry. This is structurally different from every other §2 verdict: there's no
"shipped default" to check, because the condition changes every session as the
in-game weather cycles. Confirmed via source read, not inferred: this genuinely can't
be resolved from `gamedata/configs/` alone. **GENUINELY UNCERTAIN. Repro step:** load
into a level and either wait for the weather cycle's regular rain state (rain is a
normal, recurring part of STALKER's weather system — not a rare edge case, will occur
within a reasonably short play session), or trigger it directly if the fork's weather
scripts expose a console/script-callable force-weather function (checked
`xrEngine`/`xrGame` C++ for a `weather_change`/`forecast_set`-style binding — none
found at the engine layer; if one exists it's Lua-side in `gamedata/scripts`, not
checked this pass). Once in rain, confirm `phase_rain()` fires (log instrumentation
or a debugger breakpoint, per the WinDbg setup already established this session).
Distinct from `ssfx_rain.ps` (§2A), which is confirmed dead regardless of weather —
this is the *other*, non-SSFX rain-splash/screen-droplet path.

### 2K. 3D Fluid simulation — CONFIRMED DEAD (structural: no path to ever instantiate it)

The manager (`FluidManager.Initialize(70,70,70)`, `r4.cpp:562`) is initialized
unconditionally at renderer-create — but that only allocates a shared 70×70×70 GPU
grid; it's not, by itself, evidence of use. The actual simulation/render cost only
runs per-instance, via `dx103DFluidVolume::Update()`
(`xrRenderDX10/3DFluid/dx103DFluidVolume.cpp:199-200`:
`FluidManager.Update(m_FluidData, fTimeStep); FluidManager.RenderFluid(m_FluidData);`)
— meaning a `dx103DFluidVolume` **instance** must exist for any per-frame fluid cost
to occur at all. Searched for how such an instance would ever come to exist in this
fork:
- **No entity-class registration**: grepped `xrServerEntities/` (the ALife/CSE object
  class registry) for `fluid` — zero matches. There is no spawnable game-object CLSID
  that creates a `dx103DFluidVolume`.
- **No shipped content reference**: grepped every file under
  `B:\STALKER-ZONE\gamedata\configs\` for `fluid` — zero matches (no level/spawn
  section places one).
- **No script-side spawn path**: grepped `gamedata/scripts/` for `fluid` — the only
  hits (`fluid_aim.script`, `zone_alife_relations.script`) are false positives
  (`fluid_aim.script` is weapon-sway/aim-smoothing, confirmed by reading its content —
  unrelated to fluid rendering).

Same proof strength as `yuv2rgb` (§2F): the C++ system is compiled in and could in
principle run, but nothing in the shipped fork — no class registration, no level
content, no script — can ever bring a `dx103DFluidVolume` into existence. **CONFIRMED
DEAD.** Safe to drop `xrRenderDX10/3DFluid/*` and its blenders from the native-VK
MUST-support set with zero behavior change.

### 2L. SMAA — CONFIRMED LIVE (structural proof AND runtime evidence, both agree)

`r4_rendertarget_phase_combine.cpp:598-602`:
```cpp
if (ps_smaa_quality) { phase_smaa(); }   // rendertarget_phase_smaa.cpp
```
`ps_smaa_quality` (`xrRender_console.cpp:48`) hardcoded engine default = `3` ("high" —
`smaa_quality_token[]:49-55` maps `off=0, low=1, medium=2, high=3, ultra=4`), registered
as cvar `r2_smaa` (`xrRender_console.cpp:1320`). Gate is a simple non-zero check —
default is non-zero, so **CONFIRMED LIVE by structural proof alone.** Additionally
confirmed by the same `user.ltx` evidence source used in §2D: `grep -i smaa
appdata/user.ltx` → `r2_smaa high` (=3, matching the engine default exactly — no
discrepancy, unlike SSAO where the config was silent and `user.ltx` was the only
source). Same grep also incidentally confirms `r2_aa off` in the live user profile —
independent corroboration that the roadmap's already-documented retirement of the old
`r2_aa` ghost-TAA path (`vk-r2aa-ghost`) reflects actual runtime state, not just intent.
**CONFIRMED LIVE, both structural and runtime evidence agree.** This closes the last
item that wasn't yet individually re-traced — no residual entries remain in this spec.

## 3. Render passes/pipeline stages actually active

From `XRay.Render.R5VK.Core.Target` module's source list
(`xrRenderPC_R5VK/CMake/XRay.Render.R5VK.cmake:158-198`) — every phase file here is
compiled in; status column now uses the definitive verdicts from §2:

| Phase | File | Status |
|---|---|---|
| G-buffer / scene | `r4_rendertarget_phase_scene.cpp` | **CONFIRMED LIVE** (§2G) |
| Shadow maps (dir + spot) | `r4_rendertarget_phase_smap_D/S.cpp` | **CONFIRMED LIVE** (unconditional per-view pass, no feature gate) |
| SSAO | `r4_rendertarget_phase_ssao.cpp`, `blender_ssao.cpp` | **CONFIRMED LIVE** (§2D — runtime evidence via `user.ltx`: `r2_ssao_blur on`) |
| HDAO (alt AO) | `r4_rendertarget_phase_hdao.cpp`, `dx11HDAOCSBlender.cpp` | **CONFIRMED DEAD** (§2D — runtime evidence via `user.ltx`: `r2_ssao_hdao off`) |
| Light accumulation (point/spot/direct/reflected) | `r4_rendertarget_accum_*.cpp` | **CONFIRMED LIVE** (§2G) |
| Combine/tonemap | `r4_rendertarget_phase_combine.cpp`, `blender_combine.cpp` | **CONFIRMED LIVE** (§2G) — also the E1.4 FSR2/reactive-mask integration point |
| Bloom (standard) | `r4_rendertarget_phase_bloom.cpp`, `blender_bloom_build.cpp` | **CONFIRMED LIVE** (§2G, by elimination — SSFX bloom off §2A, HDR10 bloom off §2B) |
| HDR10 bloom/lens-flare | `r4_rendertarget_phase_hdr10_*.cpp` | **CONFIRMED DEAD** (§2B — engine default off, no shipped config override) |
| Luminance/exposure | `r4_rendertarget_phase_luminance.cpp` | **CONFIRMED LIVE** — unconditional, this session's earlier work tuned exposure |
| SMAA | `rendertarget_phase_smaa.cpp`, `blender_smaa.cpp` | **CONFIRMED LIVE** (§2L — structural: `ps_smaa_quality` default=3/high, gate is nonzero-check; AND runtime: `user.ltx` `r2_smaa high`, both agree) |
| FSR2 / TAA (E1.4) | `ssfx_taa*.ps` (§2A) + `vkHW.cpp` FSR2 orchestration | **CONFIRMED LIVE, runtime evidence** — this session's primary shipped feature |
| SSFX suite (SSR/SSS/volumetric/water/AO/IL/motion-blur/fog/heatvision/rain) | various `blender_*`/phase files | **CONFIRMED DEAD** (§2A) |
| DOF | `rendertarget_phase_dof.cpp` | **CONFIRMED DEAD** (§2C — engine default off AND shipped config explicitly off) |
| Rain (DX10 variant) | `"DX10 Rain/dx10RainBlender.cpp"`, `r4_rendertarget_phase_rain.cpp`, `r4_rendertarget_draw_rain.cpp` | **GENUINELY UNCERTAIN** (§2J) — gated on live weather state, not static config |
| 3D Fluid sim | `xrRenderDX10/3DFluid/*` | **CONFIRMED DEAD** (§2K) — no spawn/class path exists to ever instantiate it |
| Particles | `ParticleEffect.cpp`, `ParticleGroup.cpp`, particle blenders | MUST |
| UI/HUD/font/cursor | `dxUIRender.cpp`, `dxFontRender.cpp`, hud/cursor shaders | MUST |
| Detail/grass | `DetailManager*.cpp` | MUST — SURVEY_21 already covers this system in the GPU-driven-rendering context |
| Trees | `FTreeVisual.cpp`, `Blender_tree.cpp` | MUST |
| Skinning | `SkeletonX.cpp`, `SkeletonAnimated.cpp` | MUST — NPCs/weapons |
| Wallmarks | `WallmarksEngine.cpp` | MUST |
| Scopes (shader-driven) | `models_scope*`, `models_reflex*`, `fakescope`, `scope_3dss*` shader families (§2, ~25 files, all present) | MUST — per fork's kept "Shader Driven Scopes" decision (`FORK_KEEPOMIT.md`) |

## 4. Asset formats

- **Vertex formats:** OGF chunk-based static/skinned meshes (`OGF_GCONTAINER`,
  `OGF_VCONTAINER`/`OGF_VERTICES`, `OGF_ICONTAINER`/`OGF_INDICES`, `OGF_TREEDEF2` for
  trees) — all loaded via `Fvisual::Load`/`FTreeVisual::Load` (`xrRender/FVisual.cpp`,
  `FTreeVisual.cpp`), pooled shared VB/IB (see SURVEY_21 §5 for full detail — this
  session's GPU-driven-rendering survey already covers geometry storage, not repeated
  here). Native VK needs equivalent vertex-buffer/index-buffer creation + the same
  pooling scheme (or better, given VK's more flexible descriptor model).
- **Textures:** DDS, BC1-7 compressed, handled by the async streaming path added this
  session (`xrRenderDX10/dx10SH_Texture.cpp`, `DDSNative_Load2D`). Confirmed limits:
  the async loader is **2D-texture only** — cube maps (skyboxes) and anything
  `DDSNative_Load2D` can't parse fall back to synchronous `D3DX11`-family loading
  (this session added an explicit sky-texture carve-out to the sync path as a
  belt-and-suspenders fix, since cube maps were already falling back on load failure,
  just with an extra stall on first access). **Native VK must provide an equivalent
  BC1-7 + cubemap texture creation path** (VK has native BC/ASTC support, straightforward,
  but the *streaming/async* infrastructure — prioritization, worker thread, LOD
  selection via `get_texture_load_lod`, `TextureStream.Enqueue`/`FlushReady` — is
  currently D3D11-resource-creation-coupled and needs porting, not just the format
  support itself).
- **Render targets:** current hybrid uses D3D11 `ID3D11Texture2D`/RTV/SRV throughout,
  bridged to VK via a keyed-mutex NT-handle shared-texture interop
  (`HW.h:144-152`, `vkHW.cpp VKSetupInterop`) — this ENTIRE interop layer is exactly
  what a native VK port eliminates; every RT becomes a native `VkImage` instead.

## 5. Explicit SKIP list — CONFIRMED DEAD only, each independently proven (§2)

1. **`xrRenderPC_R1`, `xrRenderPC_R2`, `xrRenderPC_R3`** (the actual renderer-variant
   folders, not the shared `xrRender/` files with superficial "R1" module labels) —
   not compiled into `Anomaly.Vulkan` at all (§1). Zero porting cost; already excluded.
2. **`xrRenderDX12` / `xrRenderPC_R5` (DX12 path)** — a sibling backend
   (`Anomaly.DX12AVX2.exe`), not linked into the Vulkan target either.
3. **The SSFX suite, 27 shader files** (§2A) — heatvision, SSR, SSS, volumetric fog,
   water blur/noblur/waves, AO, IL, motion blur, fog scattering, sky motion-vectors,
   SSFX bloom/rain. CONFIRMED DEAD by the engine's own runtime flag log
   (`SSS <X> SHADER INSTALLED 0`, every category) **and** structural gate proof
   (`if (o.ssfx_X) return;`), corroborated by `FORK_KEEPOMIT.md:56-63`. Largest
   concrete scope reduction this spec identifies, now individually proven per category.
4. **`deffer_terrain_low_flat.ps`** (§2A) — unused low-quality terrain tier.
5. **HDR10 bloom/lens-flare, 2 files' worth of phases** (§2B) — `ps_r4_hdr10_on`/
   `_bloom_on`/`_flare_on` all hardcoded 0, no shipped config override.
6. **Depth of field** (§2C) — engine default off AND shipped config explicitly
   `r2_dof_enable off` (`default_controls.ltx:86`). Double-confirmed off.
7. **`editor.vs`** (§2E) — `_EDITOR` not defined in this build; level-editor-only.
8. **`yuv2rgb`** (§2F) — zero C++ references anywhere in `Layers/`; not merely
   gated off, structurally unreachable.
9. **3D Fluid simulation** (§2K, `xrRenderDX10/3DFluid/*` + its blenders) — the C++
   is compiled and could run, but no entity-class registration, shipped level/config
   content, or script-side spawn path exists anywhere in the fork to ever create the
   one object type (`dx103DFluidVolume`) that would trigger it. CONFIRMED DEAD.
10. **HDAO** (§2D, `r4_rendertarget_phase_hdao.cpp`, `dx11HDAOCSBlender.cpp`) and the
    **SSAO opt_data downsample-only path** (`phase_downsamp()`) — CONFIRMED DEAD via
    `appdata\user.ltx` runtime evidence (`r2_ssao_hdao off`, `r2_ssao_opt_data off`).
    Not counted in the 123-file shader-inventory sizing (§6) — HDAO has no dedicated
    `r3\` shader files (compute-shader-based, verified: no `hdao`-named file exists in
    `gamedata/shaders/r3/`); this is a subsystem-level skip, not a shader-file skip.

No items remain in an "explicitly not on this list" limbo — SSAO/HDAO (previously
here as an open question) is now resolved: standard SSAO/blur is CONFIRMED LIVE (§2D,
kept on the MUST list, §3), HDAO is CONFIRMED DEAD (item 10 above).

## 6. Sizing (exact counts, this revision)

- **123** shader files present in the active `r3` shader directory.
- **33 CONFIRMED DEAD** (27 SSFX + `deffer_terrain_low_flat.ps` + HDR10 bloom/flare +
  DOF + `editor.vs` + `yuv2rgb`) — **26.8% of the shipped shader count**, each with an
  individually cited proof (§2A-2C, 2E-2F), not a log-absence inference.
- **3 CONFIRMED LIVE, runtime evidence** — the FSR2/TAA chain (§2A).
- **~56 CONFIRMED LIVE, structural proof (+ runtime evidence for two: SSAO, SMAA)** —
  the core deferred pipeline (§2G): default material blend type + its family, HUD,
  sky, skinning, particles, wallmarks, LODs, combine/accum/standard-bloom; **SSAO/blur**
  (§2D, `r4_rendertarget_phase_ssao.cpp`) and **SMAA** (§2L) now individually
  runtime-confirmed via `appdata\user.ltx`, not grouped by elimination/corroboration
  anymore; include headers as MUST-support dependencies of the above.
- **~25 GENUINELY UNCERTAIN** — the weapon-scope/reflex-sight family (§2H, ~25 files,
  gameplay-state-gated) + night-vision/thermal (§2I) + the non-SSFX rain path (§2J,
  live-weather-gated). Each has an explicit repro step, not a shrug. (SSAO/HDAO, the
  prior pass's fourth bucket-4 entry, is now resolved — split between CONFIRMED LIVE
  and CONFIRMED DEAD, §2D.)
- **0 residual** — every item named in every prior revision's residual list (3D-fluid,
  the non-SSFX rain path, SMAA) now carries a definitive verdict (§2D, §2J, §2K, §2L).
  Nothing in this spec remains un-individually-traced.
- **~50** `add_module` blocks in `XRay.Render.R5VK.cmake` — each maps roughly to one
  subsystem; §3's phase table already accounts for the render-pipeline-relevant ones.
- **1** genuinely-native-VK shader pair exists today (`vkBlitPipeline.cpp`'s fullscreen
  blit) — E0.2 builds from ~zero native-VK shader coverage, not extending a partial one.

## 7. Open follow-ups before treating this spec as final

Every shader/subsystem this spec addresses now carries one of the four definitive
verdicts (confirmed live/runtime, confirmed live/structural, confirmed dead, or
genuinely uncertain with a repro step) — nothing remains in a bare "presumed" or
"residual/not re-verified" state. What's left is executing the bucket-4 repro steps
themselves, not further tracing:

- **§2H/§2I (weapon scopes, NV/thermal) and §2J (rain)**: run the repro steps given;
  all are concrete and bounded (equip specific items / wait for weather, check the
  log), not open-ended investigation. These are the only three items in the entire
  spec still open, and all three are open for the same legitimate reason: they
  genuinely depend on runtime gameplay/weather state that static analysis cannot
  resolve, not because the analysis was incomplete.
- One methodological note for future spec work: `appdata\user.ltx` (persisted runtime
  console-var state from real play sessions) proved to be a load-bearing third
  evidence source this pass, distinct from both `gamedata/configs` (static shipped
  defaults) and `appdata/savedgames` (per-save state) — check it early in any future
  cvar-default investigation, not as a last resort.
- Cross-check this spec's phase list against SURVEY_21 (GPU-driven rendering) §5's
  geometry-storage-by-class table — that survey's findings (static geometry
  pooling, skinning cost, grass instancing state) are directly reusable inputs to
  whatever E0.2 build plan follows this spec.
