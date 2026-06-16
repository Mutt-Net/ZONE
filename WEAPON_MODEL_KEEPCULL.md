# Z.O.N.E Weapon Model / Animation — Keep/Cull Draft

Status: 2026-06-14, **candidate list for Mutt's approval** (not executed — culling
is an MO2 toggle recorded via `/cull`, §10.2). Derived from the load-order winner
manifests (`zone_wpn_models_winners.txt`, `zone_wpn_anims_winners.txt`). Full
per-mod table: `Z:\texture_upscale\zone_model_keepcull_table.txt`.

Basis: a mod earns **KEEP** by serving *winners* (files that survive conflict
resolution). **0 winners = fully overridden = culling changes nothing in-game.**
Few winners = **REVIEW** (each is a served file — dropping it falls the weapon
back to a lower-priority version or removes it; per-weapon taste call).

Tally: **37 KEEP · 10 CULL (safe) · 63 REVIEW.** §6's "one curated weapon model
set" is largely realized — **3DSS (410) is the spine** (1,335 models + 1,204
anims), and the KEEP set is GAMMA's recognized weapon backbone.

---

## CULL — 10 mods, safe (0 winners, ~243 dead files, zero in-game change)

Recommend culling all. Every one is **superseded** — its files are 100%
overridden by a newer/kept mod (the pattern: old `Replacer` base whose `patch`
version is kept, or old rework whose successor wins everything):

| Mod | Files | Superseded by |
|---|---|---|
| `23- THAP Rework - IENCE` | 161 | `375- THAP Re-work` (KEEP) |
| `86- G36Pack - Strogglet15` | 35 | `87- G36Pack patch` (KEEP) |
| `82- Abakan Replacer - Strogglet15` | 17 | `83- Abakan Replacer patch` (KEEP) |
| `88- Dragunov Replacer - Strogglet15` | 15 | `89- Dragunov Replacer patch` (KEEP) |
| `84- Saiga 12K replacer - Strogglet15` | 6 | `85- Saiga 12K replacer patches` |
| `415- M98B Reanimation - frostychun` | 4 | higher-priority provider |
| `G.A.M.M.A. Close Quarter Combat` | 2 | overridden |
| `98- Better Bolt Animations - TheShinyHaxorus` | 1 | overridden |
| `G.A.M.M.A. BAS anm fixes` | 1 | overridden |
| `284- Headlamp Reanimated - Celestrilia` | 1 | overridden |

---

## KEEP — 37 mods (the canonical set)

**Spine + major (15):** 3DSS for GAMMA (410), 3DSS ISG AK Makeover (431),
Boomsticks and Sharpsticks (76) + its patch, Burn's Optimised World Models,
Retrogue's Additional Weapons, Pretty Pistols Pack (91), G.A.M.M.A. Large Files,
G.A.M.M.A. Weapon Pack; **animation authorities:** Gunslinger Guns (312), THAP
Re-work (375), AK Family Reanimation (421), Covenant Weapon Pack 3DSS (429),
Weapons Reanimation & Rebalance / Blindside (71), GAMMA Reload Timing Fix (360),
FDDA (40) + FDDA Redone (447).

**Specialists (22)** — per-weapon packs, keep as-is: 9a91, M4A1 Siber, KSG23,
G36 patch, Dragunov patch, Abakan patch, AWAR, HOWA20, DesertTech MDR, AS VAL,
SR-2M, Pretty Pistols Reanimated, Ithaca M37, UMP, AUG (×2), BAS SR-2M, Vityaz,
Gunslinger Exo port, FDDA Enhanced, No-More-Flashlights, BAS patch.

---

## REVIEW — 63 mods (few winners — Mutt's per-item call, default KEEP)

Two sub-types, none a free cull (each serves something):
- **Misc item animations** (not weapon models): cigarette/cocaine/bandage/knife/
  bolt/headlamp/3D-PDA/"Photo of a Loved One" reanimations — FDDA-family item-use
  anims. Culling = that item reverts to vanilla animation. Cosmetic taste.
- **Minor weapon variants**: IWP SV98, Vityaz Remake, Saiga patches, MP7
  Replacer, FAL anims, EFT RSH-12, Alpha AKM, UDP-9 Carbine, etc. Culling = that
  specific weapon falls back / drops.

Recommendation: **default-keep the REVIEW tier** — they're small, serve real
content, and the win from culling them is marginal. Revisit only if chasing a
specific weapon's look or a leaner install.

---

## Action

1. **Approve the 10 CULL** → toggle off in MO2 → record via `/cull` (zero-risk,
   the clean §6 long-tail trim).
2. KEEP set stands as the curated weapon model/animation library.
3. REVIEW tier: optional, per-taste; no action needed for §6 completion.
