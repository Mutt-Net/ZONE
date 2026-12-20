# Z.O.N.E Fork — Deferred Polish (non-game-breaking)

Status: 2026-06-19. Parked during fork assembly (Mutt's call): graphical polish,
cosmetic gaps, and non-blocking bugs are deferred to a **dedicated polish pass**
*after* the structural domain flips (F1–F5) are proven. None of these block
gameplay-logic validation; the fork boots and plays (F0 passed, 10/10 modules).
Recorded here so nothing is lost.

## Limb UI — graphical body-diagram (polish pass, Mutt 2026-06-19)

The HUD limb indicator (`zone_hud`, bottom-left, damage-gated, fading) and the
inventory health readout currently show limb damage as **text** (`LIMB NN%`).
Mutt wants a **graphical body-diagram** — a limb silhouette with each part
tinting red as it's hurt — but deferred to the polish pass. Scope when reached:
limb-part textures/sprites (head/torso/2 arms/2 legs), a layout (HUD indicator
and/or the owned `zone_inventory` status surface, `status_body`), and tinting
driven by `zone_survival_medical.limbs` (the data + severity colour logic already
exist in `zone_hud.severity_rgb`). The text version stays until then.

## Render / §3.3 (the big one)

The fork omits GAMMA's shader/weather/tonemap stack; ZONE's replacement isn't
authored. Symptoms on the current profile:
- **Black sky** — log loads `sky\af3_*` textures, but the sky/sun shaders that
  render them come from the omitted Enhanced Shaders + Atmospherics (af3 weather +
  shader stack are one inseparable unit, per Phase 1). Skies Redux (textures only)
  can't fix it.
- **Graininess** — `r2_ssao st_opt_high` with `r2_ssao_blur off` = raw grainy AO;
  `r2_aa off`/`r2_smaa off` (no AA); `r__tf_mipbias -0.5` (over-sharpen); `ssfx_*`
  settings referencing the omitted Screen Space Shaders.
- **Overexposure** (earlier finding) — base tonemapping vs GAMMA's.

**Quick interim mitigations** (console `~`, no §3.3 work): `r2_ssao_blur on`
(or `r2_ssao off`), `r__tf_mipbias 0`, `r2_smaa on`.

**Decision pending** (deferred): author ZONE's §3.3 render/weather pipeline
(correct end-state, big engine+config track) **vs** keep a minimal interim shader/
weather mod (Enhanced Shaders + a weather) as substrate. ZONE render authoring is
orthogonal to the domain flips — it can be its own track later.

### Renderer-tech candidates (Mutt 2026-06-21)

Engine-team work (ARDOUGNE / `engine/` submodule) — xray-monolith is a pre-PBR
X-Ray derivative, so the heavy items are genuine renderer rewrites, not config
flips. Split by which problem they attack:

**A. Graphics LOAD / frametime stability** — the concrete justification is the
**F6 validation σ finding** (2026-06-20): the fork's avg FPS + 1% lows beat the
lean Rostok anchor, but frametime **σ was ~20–24 ms vs the anchor's 12–13** —
texture/mesh **streaming hitches** from the full 340-mod weapon set. These target
that directly:
- **Virtual texturing** — most on-target; streams texture tiles vs whole textures,
  kills the streaming-σ spikes. High value, deep work.
- **GPU-driven rendering** — indirect draws + GPU-side submission/cull; cuts the
  CPU-side frametime where xray spikes. Big lift, big payoff for draw-heavy scenes.
- **Modern occlusion culling** (HiZ/GPU) — replaces xray portal/sector + HOM; less
  overdraw, fewer draws → steadier frametimes.
- **Temporal upscaling** (FSR/XeSS/TAAU) — render lower, upscale; straight perf
  headroom. Shares temporal infra with TAA — do them together.

**B. §3.3 authored visual identity** — the deferred render-rebuild itself (black
sky, no AA, tonemapping):
- **PBR material system** — biggest visual jump + biggest rework (renderer is
  pre-PBR).
- **Clustered lighting** — efficient many-dynamic-lights; underpins PBR + volumetrics.
- **TAA** — closes the AA gap noted above (`r2_aa off` graininess); tames specular
  shimmer.
- **Volumetric fog** — atmosphere quality, part of the weather rebuild.
- **Material layering** + **height-blended terrain** — authoring/terrain fidelity;
  lower priority, polish-on-top.

**Suggested sequencing:** TAA + temporal upscaling first (cheapest near-term; hits
the AA gap *and* perf headroom), then virtual texturing / GPU-driven culling as the
real fix for the streaming σ, then PBR + clustered lighting + volumetrics as the
full visual-identity rebuild.

## Weapon models (coherent-set pass)

Weapon model/anim mods are a tightly-coupled DLTX override web — a cherry-picked
subset breaks the template chains (the `wpn_mk47_tcwp_snd_shoot` duplicate crash).
**Plan:** enable the *full* GAMMA weapon-mod set minus the 10 culled bases
(`WEAPON_MODEL_KEEPCULL`) as one coherent block, not a classifier subset. Deferred;
weapons run vanilla until then. (Fork profile currently has no weapon packs.)

## Visual asset layering

The non-weapon visual KEEP tier (creatures/world models/audio/particles/maps/
fonts) is in the current 74-mod profile (`zone_profile_f0_modlist.txt`). Further
asset polish (the full KEEP set, REVIEW-tier taste calls in `FORK_KEEPOMIT.md`) is
deferred to the polish pass.

## Item-use / inspect animations (KEEP batch — deferred to asset pass)

Confirmed missing in-fork 2026-06-19 (Mutt): no eat/drink/heal/bandage/inspect
animations. Cause: the **entire FDDA animation stack is disabled** in
`zone_profile_f0_modlist.txt` — `40 FDDA`, `447 FDDA Redone`, `371/378 Enhanced`,
`FDDA Rework`, `39 RemadeAnimations`, `95 weapon inspection`. All KEEP assets,
never layered into the 102-mod profile. **Not a regression** — the mods just
aren't on. FDDA *core* item-use anims (food/drink/drugs/bandage) are fairly
independent and safe to enable early; the FDDA *Enhanced* layers share the
Gunslinger/MFS framework with the weapon reanimations (the coupled all-or-nothing
DLTX web), so those land with the **F4/F6 coherent weapon pass**. Decision
(Mutt 2026-06-19): keep parked, layer all KEEP animations together at the asset
pass rather than pulling FDDA forward mid-F1.

## Other parked cosmetic/non-blocking

- Vanilla starting loadout (GAMMA loadout mods omitted) — content/config choice.
- Any UI layout nits from the adopted inventory against substrate XML.
- Engine watchlist cosmetics (PDA low-res, zoom flicker, light bleed) from
  `measurements/RESULTS.md`.

---

**Focus instead:** game-breaking issues only + the structural fork assembly —
next is **F1, the economy/itms_manager keystone flip** (`FORK_ASSEMBLY_RUNBOOK.md`).

## Engine (deferred): DX12 device-reset crash on applying video options

`CHW::Reset` → `m_pSwapChain->ResizeBuffers` FATALs (dx12HW.cpp:510) when video
options are applied (`ui_options On_Accept` → device reset). Separate path from
the present-path hardening done earlier. **Do not change video settings in the
DX12 exe** until this reset path is hardened. (Surfaced 2026-06-19 chasing the
deferred graphics — stop touching render entirely.)

## Inventory interface sounds (cosmetic): missing/invalid .ogg

Non-fatal: `inv_move_all.ogg` / `inv_trade.ogg` not found, and `inv_open/close/
slot/ruck.ogg` "Invalid ogg-comment version". The adopted ui_inventory expects
GAMMA interface sounds the fork omits/re-encodes. Inventory opens fine; just
logs warnings. Fix in the polish pass (ship the interface sounds in ZONE Core or
guard the sound_object calls).

## Engine: DX12 render broken without the shader stack — RESOLVED 2026-06-19

The DX12 exe (renderer_r5) expected the Screen Space Shaders / ssfx stack to
create the standard SSAO render resources. The SSS integration had commented out /
mis-gated those creations, so with the shader stack omitted (§3.3) the render
PIPELINE crashed on load — `CRenderTarget::phase_ssao` access-violation, two nulls
in sequence:
- `rt_ssao_temp` (used at phase_ssao:16) — creation was commented out entirely.
- `s_ssao` shader (bound at phase_ssao:67) — created only under `o.ssao_opt_data`,
  but `phase_ssao()` runs on `o.ssao_blur_on`.

**Fix (engine, `r4_rendertarget.cpp`):** restored both creations in a block gated on
`o.ssao_blur_on && !(hdao && ultra)` — matching the phase's own gate. Commits
`9016b26da` (rt_ssao_temp) + `79608e0cc` (s_ssao) on engine `dev`; rebuilt
`AnomalyDX12AVX2.exe`, deployed to `bin`. **DX12 + ZONE Textures now boots and
plays** (native DDS loader handles BC7). Player-confirmed 2026-06-19.

If a further ssfx-conditional standard-path resource surfaces a null later, it's
the same class — harden it the same way (gate the creation on the phase's own flag).

## F6 weapon coherent-set — blocked on ZONE Weapon Sounds missing sound_layers (2026-06-20)

> **2026-08-04 note:** "82 mods" below reflects the batch size at the moment of
> *this specific crash*, an early candidate set (`5bceaa8`). The batch was
> iterated on (340 → 179 → **336**, final: `2891594`) before landing per
> `FORK_KEEPOMIT.md`'s "the weapon-model web is all-or-nothing" finding — see
> that doc's 2026-08-04 reconciliation finding for the current, accurate count
> and full history. Left as originally written below since the crash and its
> fix are accurate as a historical record for the state they describe.

F6 weapon/animation batch (82 mods, `zone_profile_f6_modlist.txt`) crashes at
`InitSettings` / `CInifile::Load`: `Can't find include file:
sound_layers\wpn_AR_sounds.ltx`. Root cause: weapon packs `#include` the
weapon sound-LAYER configs (`configs\items\weapons\sound_layers\wpn_*_sounds.ltx`)
which live in `274- Dark Signal Audio Pack` (omitted, superseded by **ZONE Weapon
Sounds**) — but ZONE Weapon Sounds shipped only the normalized `.ogg`, NOT the
`sound_layers\*.ltx` scaffolding. So the weapon configs' includes dangle.

**Fix DONE (2026-06-20):** copied the 10 `sound_layers\*.ltx` from **JSRS (67)**
into `ZONE Weapon Sounds/gamedata/configs/items/weapons/sound_layers/`
(wpn_ar/rifle/pistol/lmg/shotgun/smg/sniper/sd/sd_upgraded/explosion). JSRS is
the right source — ZWS's `.ogg` was normalised from JSRS's layout (the `_gunfire`
pool + `_shared/545` far/dist/mid/tail all match): a 60-ref sample resolved
59/60 (~98%) against ZWS. So the weapon packs' `#include` now resolves with ZONE
audio underneath. NB the crash's `wpn_AR_sounds.ltx` (caps) is the same file on
the case-insensitive FS — was purely a missing-file issue.

**TODO:** the ZWS build tool (`tools/zone_sound_*`) should copy these layer-LTX
as part of building the mod, so it's reproducible — currently added by hand.

**Re-test:** re-apply `zone_profile_f6_modlist.txt` (82 weapon mods) and boot.
Expect it to clear the sound_layers crash; the weapon DLTX web is deep, so watch
for the NEXT missing coupled dependency and chase it the same way.

## Lesson (2026-06-20): DX12 device hangs wedge the GPU driver — reboot to clear

Symptom seen: after the F6 InitSettings crash + an exclusive-fullscreen launch
hang, every subsequent launch HUNG before the log even opened (log never
truncated from the prior crash content). Ruled out screenmode, branding, shader
cache, MO2 overwrite — all software-clean. Cause: a wedged GPU driver / DX12
device state from the string of DX12 device crashes/hangs. **Fix: reboot the PC.**
A pre-log launch hang that survives every software change, after DX12 device
crashes, == wedged driver — reboot first, don't chase configs. Also reaffirmed:
**do not use exclusive `rs_screenmode fullscreen` on the DX12 build** (flaky
device path, same family as the deferred alt+enter/options device-reset crash);
use `borderless`.

## Magazine system (deferred — Mutt 2026-06-20)

The F6 weapon block excludes the magazine mods (`207- Mags Redux` / `Anomaly
Magazines` variants). NB GAMMA itself ships them **disabled** (every `207-` line
is `-` in the GAMMA profile) — Mutt's experience is the mag system was always
broken/WIP on GAMMA. The enabled weapon mods that reference its globals
(`magazines`/`magazine_binder`/`stack`/`actor_stash_patch` — Weapon Parts
Overhaul, UDP-9, Quick Action Wheel, etc.) **guard** those calls, so they run
fine with mags off (as in GAMMA). **Decision: keep mags off for now; Mutt would
consider adding it later** — would mean picking one `207-` variant + verifying the
guards/stack interplay. Not a blocker; the weapon block runs without it.
