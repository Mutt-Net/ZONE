# SURVEY 06: Perk-Based Artefacts System

Two parallel forks exist:

| Fork | File | Lines | Status |
|------|------|-------|--------|
| **GAMMA** (active) | `perk_based_artefacts.script` | 4,842 | Currently used in GAMMA |
| **Demonized** (legacy) | `perk_based_artefacts.script` | 3,307 | Older version, replaced |

---

## 6.1 Architecture

### Files Involved
| File | Lines | Purpose |
|------|-------|---------|
| `perk_based_artefacts.script` | 4,842 | Core logic: perk tables, belt polling, hit/death handlers |
| `perk_based_artefacts_mcm.script` | ~200 | MCM configuration options |
| `perk_based_artefacts_item_properties.script` | ~300 | Tooltip injection for UI |
| `perk_based_artefacts_bone_mapper.script` | ~200 | 102 artefact→bone mappings |

### Instance Model
- Each player (actor) has an instance stored in `perk_tables["main"]`
- NPCs can also have instances (allows NPC artefact effects)
- Instance-per-owner pattern enables different perk configurations per character

---

## 6.2 Engine Callbacks Used

| Callback | Type | Purpose |
|----------|------|---------|
| `actor_on_update` | Polled (every ~1.5s) | Belt artefact scan → check_and_apply_perk |
| `actor_on_before_hit` | Event | Hit processing → artefact hit effects |
| `actor_on_hit_callback` | Event | Post-hit → artefact on-hit effects |
| `actor_on_death_callback` | Event | Death → artefact death effects |
| `actor_on_item_take` | Event | Item pickup → perk reset/reapply |
| `actor_on_item_drop` | Event | Item drop → perk cleanup |
| `actor_on_before_hit_belt` | Event | Belt resistance adjustment |
| `npc_on_before_hit` | Event | NPC hit processing |
| `npc_on_death_callback` | Event | NPC death effects |
| `monster_on_before_hit` | Event | Monster hit processing |

### Mixed Polled + Event Architecture
- Belt artefacts are **polled** every ~1.5s in `update()`:
  - `get_belt_artefact_list()` → compare current vs previous
  - Add/remove newly detected artefacts
  - `check_and_apply_perk()` for each active artefact
- Hit/death/trade/item-drop are **callback-driven**:
  - Directly hooks into `_g.script`'s `grok_bo` pipeline
  - `actor_on_before_hit`, `actor_on_hit_callback`, `actor_on_death_callback`

---

## 6.3 Perk Table Structure

Each entry in `perk_tables["main"]`:
```lua
[artefact_section] = {
    perk = { ... },               -- Active effects (stat modifiers, timers)
    perk_on_hit = { ... },        -- Effect on being hit
    perk_on_hit_owner = { ... },  -- Effect when owner hits something
    perk_on_death = { ... },      -- Effect on death (victim)
    perk_on_death_owner = { ... },-- Effect when owner kills
    max_count = number,           -- Max stack count
    stack = number,               -- Current stack
    weight = number,              -- Weight/priority
    is_disabled = bool,           -- MCM toggle
    bonemap = section,            -- Bone attachment mapping
}
```

### Perk Types (100+ defined)
Perks modify:
- **Stats**: health, stamina, radiation, bleeding, psi, weight, speed, jump
- **Resistances**: chemical, burn, shock, fire, wound, telepatic, radiation, strike
- **Weapons**: damage multiplier, fire rate, recoil, spread, handling
- **Regeneration**: health regen, stamina regen
- **Special**: night vision, thermal vision, detect anomalies, anti-bleeding, invulnerability frames

---

## 6.4 GAMMA vs Demonized Fork Differences

| Aspect | GAMMA Fork | Demonized Fork |
|--------|-----------|----------------|
| Lines | 4,842 | 3,307 |
| Perk tables | 100+ entries, fine-grained | Fewer entries, more general |
| Tooltip injection | Separate script | Inline |
| Bone mapper | Separate script (102 mappings) | Inline |
| MCM | Separate script | Inline |
| NPC support | Yes (perk_tables per NPC) | Limited |
| Engine hooks | CQC's grok_bo pipeline | Direct _g.script hooks |
| Performance | Belt polled ~1.5s | Belt polled similar |

---

## 6.5 Key Functions

| Function | Lines | Purpose |
|----------|-------|---------|
| `update()` | ~200 | Poll belt artefacts, detect changes, apply/remove perks |
| `check_and_apply_perk(artefact, slot)` | ~400 | Process a single artefact's perk table |
| `add_perk(instance, perk, stack)` | ~100 | Apply perk effects to actor stats |
| `remove_perk(instance, perk)` | ~80 | Remove perk effects, restore baseline |
| `actor_on_before_hit(actor, hit, bone)` | ~150 | Process artefact hit modifiers |
| `actor_on_hit_callback(actor, hit, bone)` | ~100 | Post-hit artefact effects (procs) |
| `actor_on_death_callback(victim, killer)` | ~50 | Death-triggered artefact effects |
| `get_belt_artefact_list(actor)` | ~30 | Enumerate belt artefacts |
| `perk_bone_map(artefact)` | ~200 | Map artefact to target bone for effect |
| `save/load_state` | ~50 | Persist artefact state to save |

---

## 6.6 GAMMA-Specific Additions

1. **Integration with CQC's `grok_bo` hit pipeline** — hooks into the same hit processing as xrs_facer and damage balancer
2. **Extended perk tables** — 100+ artefact-specific perk entries vs ~50 in Demonized
3. **102 bone mappings** in separate file — determines where artefact effects apply on the body
4. **MCM configuration** — separate file allows toggling individual artefact perks
5. **Item property tooltip injection** — separate file shows perk info on artefact tooltips
6. **Invulnerability time integration** — reads/writes `bind_stalker_ext.invulnerable_time` for godmode artefacts

---

## 6.7 ZONE Implications

| Aspect | ZONE Plan |
|--------|-----------|
| 100+ perk tables | Replace with config-driven system (zone_artefact_perks.ltx) |
| Polled belt check | Keep event-driven, remove polling |
| Per-artefact scripts | Data-driven: artefact config defines perks, not per-artefact Lua code |
| Bone mapper | Keep (engine needs bone IDs) |
| Tooltip injection | Merge into zone_ui |
| GAMMA-specific perks | Review and consolidate |
| NPC instances | Keep (useful for mutant artefacts) |
