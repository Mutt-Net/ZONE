# Z.O.N.E Fork — Deferred Polish (non-game-breaking)

Status: 2026-06-19. Parked during fork assembly (Mutt's call): graphical polish,
cosmetic gaps, and non-blocking bugs are deferred to a **dedicated polish pass**
*after* the structural domain flips (F1–F5) are proven. None of these block
gameplay-logic validation; the fork boots and plays (F0 passed, 10/10 modules).
Recorded here so nothing is lost.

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

## Engine (deferred, significant): DX12 render broken without the shader stack

The DX12 exe (renderer_r5) expects the Screen Space Shaders / ssfx shader library
(`ssfx_water_ssr`, `ssfx_ao`, the SSAO phase). With the shader stack omitted
(§3.3), the render PIPELINE crashes — `CRenderTarget::phase_ssao` access-violation
on load (null RT), independent of `r2_ssao` value. So DX12 render isn't deferrable
polish — it's blocking play. Resolution paths (all later/§3.3 track):
- keep an interim shader stack (Enhanced Shaders 188 + SSS 190) IF r5-compatible;
- author ZONE's §3.3 shader/render set;
- or rebuild a DX11 exe from the current engine tree (has the native DDS loader)
  so DX11 + ZONE Textures works.

**For fork-assembly validation now: use DX11 (R4) — base shaders, no ssfx, stable
(Phase 1 confirmed). The existing DX11AVX exe (Jun 6) predates the native DDS
loader (Jun 13), so run it with ZONE Textures DISABLED (BC7 would assert on
D3DX11). Gameplay/domain validation is renderer-independent.**
