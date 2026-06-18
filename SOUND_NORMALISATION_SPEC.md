# Z.O.N.E Weapon-Sound Normalisation — Spec (handoff)

Status: 2026-06-14. The audio analog of `PIPELINE_REQUIREMENTS.md`. Defines the
**outlier-only, per-weapon** loudness pass that makes weapons consistent across
the three competing sound packs without flattening their character.

Decision locked (Mutt): **Approach B (outlier-only)** + **Oleh's as the baseline
reference.**

---

## 1. The problem this fixes (and the one it must NOT cause)

The ZONE weapon-sound set is the winner-resolved union of 66 mods, dominated by
three packs with different loudness philosophies: **Oleh's** (2,042, the priority
winner), **Dark Signal** (1,224), **JSRS** (503). The audible defect is **weapons
jumping in volume when you switch between them** — pack X's rifles are several LU
louder than pack Y's.

**THE TRAP — do not flatten all sounds to one loudness.** Weapon sounds are not
one loudness class: a gunshot is *intentionally* ~15–25 LU louder than a bolt
click, mag tap, or safety toggle. Normalising every `.ogg` to a single target
LUFS would make mechanical clicks as loud as gunfire — destroying the design.
This is the equivalent of upscaling a normal map as colour: technically "done,"
actually ruined.

**Therefore: normalise per-WEAPON, not per-file.** Compute one gain per weapon's
sound group and apply it uniformly to that weapon's whole set — this fixes the
inter-weapon / inter-pack jumps while preserving each weapon's internal
shot-vs-click dynamics.

---

## 2. Source

The 5,160 winners in `Z:\texture_upscale\zone_wpn_sounds_winners.txt`
(`relpath <TAB> winning_mod`). Process in place; preserve paths.

---

## 3. Grouping (the key step)

Group the winners by **weapon**, using the path under `sounds/weapons/`:
- folder form `sounds/weapons/<weapon>/<file>.ogg` → group key = `<weapon>` dir;
- flat form `sounds/weapons/<weapon>_<event>.ogg` → group key = the weapon prefix.
A "weapon group" is all sounds (shots, reloads, mechanical, tails) for one
weapon. **Gain is decided once per group and applied to every file in it.**

### 3a. Structural reality (measured 2026-06-18 — the model has a gap here)

`sounds/weapons/` is **not** purely per-weapon. The 5,160 winners break down as:
- **WEAPON dirs** — 198 groups, 1,966 files (243 fire-named). The §3 per-group
  model fits these: mixed shot+reload+mechanical, gain anchored on the fire
  sound, preserves internal dynamics. ✅
- **MECHANICAL pools** — `_bolt`, `_dryfire`, `_rattle`, `_shared`, `generic`,
  `bolt`, `rattle`: quiet single-class. **Leave untouched** (the §1 trap). ✅
- **SHARED shot-pools** — `_gunfire` (1,132), `_sd` suppressed (573), `_boom`
  (190), `_cracks` (122): GAMMA's audio is *layered* — a weapon's shot = a
  shared body from these pools, referenced per-weapon in the ltx. **These hold
  61% of all audio and the actual loud bodies, yet per-group gain does NOT fix
  them.** `_gunfire` alone is **560 Oleh's + 555 Dark Signal** — a 50/50 mix of
  the two most loudness-divergent packs in one group. A single group gain shifts
  the whole pool and leaves the inter-pack gap intact.

**Open decision (blocks the shot-pool half of Pass 2):** shared shot-pools are a
*single loudness class* (all gunshots), so normalising them **per-file** toward
baseline is safe — it does not flatten across classes (the trap only bites when
a group mixes shots and clicks, which these don't). Proposed refinement:
- WEAPON dirs → per-group gain (§3, as written).
- SHARED shot-pools → per-file (or per pool×pack) toward baseline.
- MECHANICAL pools → untouched.

The tooling (`zone_sound_{measure,plan,apply}.sh`) currently implements the
group-level model; the per-file shot-pool path is the pending refinement once
Mutt picks the approach.

---

## 4. Two-pass process

**Pass 1 — measure (no writes):**
- Per file: **integrated loudness (LUFS, EBU R128 / `ffmpeg ebur128` or
  `loudnorm` in measurement mode)** + **true-peak (dBTP)**.
- Per weapon group: derive a **reference level** = the loudness of the group's
  primary fire sound (`*_shoot*`/`*_fire*`/`*_shot*`); if none identifiable, the
  group's loudest sustained sound. This represents "how loud this weapon is."
- **Baseline** = the **median reference level across Oleh's weapon groups** (the
  priority winner). That number is the target all weapons are judged against.

**Pass 2 — correct outliers only (B):**
- A weapon group is an **outlier** if its reference level deviates from baseline
  by more than the tolerance band (**default ±3.0 LU** — tunable).
- For each outlier group, compute one gain = (baseline − group_reference),
  **clamped** so no file in the group exceeds the true-peak ceiling
  (**−1.0 dBTP**); apply that single gain to **every file in the group**.
- **Non-outlier groups are left untouched.** Most of Oleh's set (the baseline) is
  by definition in-band and won't move.

---

## 5. Preserve / do-not-touch

- **Gain only.** No EQ, no compression, no dynamics processing — only a flat
  level offset per group.
- **Keep format `.ogg`, sample rate, and channel count** (mono vs stereo is
  intentional — do not resample or downmix).
- **True-peak ceiling −1 dBTP** on output to prevent clipping after gain.
- Re-encode `.ogg` at a **transparent quality** (≥ the source bitrate; don't
  degrade) — or, if the engine tolerates it, gain in-place without full
  re-encode where the container allows.

---

## 6. Edge cases

- **Very short SFX (< ~0.4 s)** — clicks, taps, single mech sounds: integrated
  LUFS is unreliable. Inherit the **group gain** (they ride the weapon's offset);
  never measure/normalise them individually.
- **Silence / near-silent files**: skip (no measurement, no gain).
- **Tails / reverb-outs**: part of the group, ride the group gain.
- **Non-weapon strays** that slipped into the winner list (ambience, voice):
  exclude — only `sounds/weapons/**` weapon groups are in scope.

---

## 7. Acceptance test (before the full run)

Pick **3 weapons from 3 different packs** (one Oleh's, one Dark Signal, one
JSRS). Run the pass, load in-engine, fire all three back-to-back:
- **No jarring volume jump** between weapons (the fix). ✅
- **Within each weapon, shots still dominate clicks/reloads** (dynamics
  preserved — the trap avoided). ✅
- No clipping/distortion on the loudest shot (true-peak ceiling held). ✅

---

## 8. Open knobs (Mutt to confirm if defaults aren't right)

1. **Tolerance band** — default **±3.0 LU** (fix the jarring, ignore the subtle).
   Tighter = more uniform, looser = more character preserved.
2. **True-peak ceiling** — default **−1.0 dBTP**.
3. **Reference-sound heuristic** — fire-sound by filename; confirm the naming
   patterns (`_shoot`, `_fire`, `_shot`) cover the packs, or supply the list.
