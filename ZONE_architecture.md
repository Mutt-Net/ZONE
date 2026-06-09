# Z.O.N.E — Architecture & Mod Curation Design
**Zone Optimised Native Engine** | Fork of STALKER Anomaly / xray-monolith  
*Working Document — Engine: DX12 / AVX2 / MT online · Vulkan paused*

---

## 1. Design Philosophy

GAMMA's failure mode is accumulation without accountability — 400+ addons from hundreds of authors with no unified contract, no asset standard, no script isolation, no defined load order semantics. The result is a modpack that works by luck, breaks by default, and is impossible to extend predictably.

ZONE's contract is the inverse:

> **Every included component must justify its presence against the core pillars. If it can't, it's cut.**

The project's near-term thesis is narrower than the full feature list below: **distill stability and performance first.** Co-op (Section 9) is explicitly downstream and does not begin until the stabilization phases are complete and stable. Everything in this document is ordered around that priority.

### Core Pillars
1. **Survival loop** — scavenging, hunger/thirst/bleed, sleeping, weight management
2. **Crafting & repair** — weapon/armour parts, field repair, cooking, meds
3. **A-Life simulation** — NPC faction dynamics, population ecology, emergent zone behaviour
4. **Tactical combat** — authentic ballistics, AI threat response, anomaly danger
5. **4-player co-op** — all of the above networked, no compromises to single-player depth

Everything else is evaluated against these five. Cosmetics and QoL are permitted only if they don't add Lua surface area or asset conflicts.

---

## 2. Language & Tooling Policy

The instinct to "rewrite in Rust and assembly" was evaluated and largely rejected — not on taste, but because **none of ZONE's actual failure classes are language problems.** The crash classes live in unstructured Lua and accumulated entropy (see Section 5), not in C++ memory unsafety. A language port addresses nothing here and discards a working foundation. Policy:

### 2.1 Engine — stays C++ (xray-monolith fork)
The entire value of ZONE being a *fork* is inheriting a working renderer, A-Life sim, the X-Ray level/spawn format, asset loaders (.ogf/.omf), netcode, and ~two decades of baked-in bugfixes. A Rust rewrite is not a rewrite — it is "write a new engine from zero," a multi-year team effort that throws away the DX12/AVX2/MT work already done. Rust's borrow checker buys little against problems that are gameplay-determinism and format-compatibility, not memory safety. **No engine rewrite.**

### 2.2 Gameplay logic — stays Lua
Hot-reload and a fast edit loop are the entire reason gameplay lives in Lua. Porting it to native kills iteration speed and forces a recompile for every balance tweak. Gameplay stays Lua; it is disciplined and isolated (Section 5), not relocated.

### 2.3 Rust — confined to clean-boundary, greenfield components only
Rust earns its place exactly where the boundary is already clean and the code is new:
- **`tools/`** — `asset_validator`, `script_linter`, `installer`. Standalone CLIs, single static binaries, zero engine coupling. Build these in Rust freely, independent of any engine decision.
- **Co-op networking layer** (later phase) — brand-new, concurrency- and state-heavy, the one place the borrow checker genuinely earns its keep. Built as an isolated component behind a C ABI (DLL the engine loads, or sidecar the Lua layer talks to), only once the stabilization phases are stable.

### 2.4 SIMD — intrinsics, not hand-written assembly
"AVX2 done" means `__m256` intrinsics, which is correct. Hand-written asm loses to compiler register allocation and instruction scheduling in the overwhelming majority of cases and is unmaintainable across MSVC/Clang. Drop to hand-asm only for a specific, *profiled*, proven-deficient kernel — and even then intrinsics (`std::arch` on the Rust side) almost always match it.

### 2.5 Guardrail
Every C++/Rust FFI boundary is a new failure surface — marshalling, two build systems (CMake + Cargo), ownership semantics that don't map across the ABI. A project whose thesis is *distillation* must be hostile to adding a second systems language to the core. Rust is allowed only where a clean ABI seam already exists; it must never bleed into the engine.

---

## 3. What Gets Cut From GAMMA

### 3.1 The Redundancy Pile — CUT ENTIRELY

These categories exist in GAMMA as 4–8 competing addons doing the same thing. Pick one implementation, rewrite it cleanly, remove the rest.

| GAMMA Category | Problem | ZONE Approach |
|---|---|---|
| Weapon sound packs | 6+ packs fighting over the same entries, inconsistent volume normalisation | One unified sound pass, native engine audio pipeline |
| Weapon model packs | EFT models + KUSH models + vanilla retextures all active simultaneously, z-fighting and LOD mismatches | Single model standard (see Section 6) |
| Shader/reshade stacks | SSFX + EFX + custom reshade all layered, massive VRAM overhead, shader recompile nightmare | Native Vulkan/DX12 shader pipeline, zero reshade |
| NPC texture packs | 3–4 NPC skin packs with no faction coherence | One consistent faction-based texture set |
| Reticle/optics packs | 5 different reticle replacers stacked | Unified optics system, one reticle standard |
| Icon packs | Multiple HD icon sets conflicting | One icon pass, consistent art direction |
| Ammo description addons | 3 addons all modifying the same `.ltx` sections | Baked into core config |
| Map expansion packs | Multiple addons adding overlapping map markers | One map system |
| Movement sound packs | Oleh's + 2 others modifying same callbacks | One movement audio system |

### 3.2 Gameplay Systems — CUT OR REWRITE

| GAMMA System | Why Cut | Replacement |
|---|---|---|
| Warfare A-Life overhaul | Explicitly marked unstable in GAMMA's own modlist | Rewrite A-Life config natively, no Warfare dependency |
| Fluid Relations | Marked as disabled by default — broken | Faction relations baked into base config |
| Companions system (full) | High Lua surface area, desync nightmare for co-op, 5 competing companion addons | Stripped to bare skeleton, co-op players replace companion slot |
| Combine all items | Marked "potential crash with some items" in GAMMA's own notes | Cut |
| Afterglow Ending | Disabled even in GAMMA — broken | Cut |
| MagsRedux full stack | Extremely high Lua complexity, major source of nil deref crashes | Keep magazine simulation concept, rewrite as single unified script |
| Trader Overhaul full | Conflicts with GAMMA economy | Single economy config, no addon dependency |

### 3.3 Visual Bloat — CUT

- All reshade presets and injectors (replaced by native pipeline)
- Duplicate NPC animation packs (keep one clean set)
- Redundant weather presets (keep one authored weather config)
- HD Glowsticks patch stack (3 patches for one item — rewrite the item)
- Binocular / Torch reanimation addons (rewrite as engine-level feature)
- All "immersion" screen effect addons (film grain, vignette stacks) — expose as single MCM toggle

---

## 4. What Stays — The Core Stack

### 4.1 Engine Layer (your work)
```
xray-monolith (themrdemonized base)
├── DX12 render backend            ✅ done — current measurement baseline
├── AVX2 SIMD optimisation         ✅ done (intrinsics, not asm)
├── MT scheduler                   ✅ done
├── Vulkan render backend          ⏸ paused — resume off critical path
├── DLTX (script isolation layer)  keep
└── MCM (mod config menu)          keep — critical for user tuning
```
DX12 + AVX2 + MT is sufficient to build, run, and **measure** — which is all the stabilization work needs. Vulkan is a second backend (portability/robustness win) but is not on the critical path to the stability/performance thesis and is paused until the cull and script restructuring land. If resumed, it should be landed to a clean checkpoint rather than left at partial state.

### 4.2 Survival Systems — KEEP, consolidate into single scripts
```
survival/
├── needs.script          — hunger, thirst, sleep (single unified script)
├── medical.script        — body part damage, bleed, infection, pain
├── radiation.script      — rad exposure, artefact protection
├── environment.script    — temperature, wetness, wind exposure
└── status_hud.script     — unified HUD output for all survival states
```
Currently these are spread across 8–12 addons with overlapping callbacks. Consolidate to a single `zone_survival` public module (one manifest entry, §5.2) that owns and loads these sub-files internally — they are not registered as independent modules.

### 4.3 Crafting & Economy — KEEP, rewrite
```
economy/
├── crafting.script       — weapon parts, armour repair, cooking, meds
├── stash_system.script   — procedural stash population (no meta stashes)
├── trader.script         — stripped trader, consumables/ammo only, no gear
└── item_registry.ltx     — single source of truth for all item definitions
```
GAMMA's crafting system is actually good — it just has 6 addons patching each other. Collapse into one owned `zone_economy` public module (one manifest entry, §5.2) that loads these sub-files internally.

### 4.4 A-Life — KEEP, tune
```
alife/
├── simulation.script      — faction population, territory control
├── combat_ai.script       — threat response, squad behaviour, retreat logic
├── anomaly_fields.script  — dynamic anomaly-field placement + The Pulse (from ZCP bind_anomaly_field)
├── spawn_config.ltx       — zone-wide population density tuning
└── faction_relations.ltx  — single authoritative relations table

zone_anomalies/            — SEPARATE module: Demonized Dynamic Anomalies Overhaul (drx_da_main)
                             new anomaly types, behaviours, and anomaly artefacts
```

**Two distinct systems, do not conflate them:**
- **`zone_anomalies`** = Demonized's Dynamic Anomalies Overhaul (mod 234, `drx_da_main`) — new anomaly *types/behaviours/artefacts*.
- **`alife/anomaly_fields.script`** = ZCP's `bind_anomaly_field` — dynamic *field placement* + the weather-triggered "Pulse" event. Folds into `zone_alife`.
A-Life is ZONE's strongest differentiator. Keep **both** anomaly systems under distinct names: Demonized's Dynamic Anomalies Overhaul as the standalone `zone_anomalies` module, and ZCP's field-placement + Pulse as `alife/anomaly_fields.script`. **Caveat:** the "architecturally clean" label on DAO predates the survey — `drx_da_main` is ~122 KB, so re-verify it against the §5 namespace/callback rules before committing to the keep. Warfare mode is cut — it's unstable and co-op incompatible.

### 4.5 Weapons — KEEP, standardise
```
weapons/
├── ballistics.ltx        — unified ballistics config, one source of truth
├── degradation.ltx       — wear rates, part damage thresholds
├── animations/           — single animation standard (see Section 6)
├── models/               — single model standard (see Section 6)
└── sounds/               — single normalised sound set
```
Key decision: **pick one weapon pack aesthetic and own it**. GAMMA tries to blend EFT-style high-detail models with vanilla-adjacent ones and it never coheres. Recommendation: EFT-sourced models where they exist, vanilla-faithful retextures where they don't — but with a unified material standard.

### 4.6 UI — REWRITE
```
ui/
├── hud.xml               — clean, minimal HUD — survival stats, compass, no icon clutter
├── inventory.xml         — GAMMA-style grid inventory, cleaned up
├── map.xml               — unified map with campfire display, single addon
├── pda.xml               — stripped PDA, remove unused tabs
└── main_menu.xml         — new visual identity
```
GAMMA's UI is a patchwork. Multiple addons modifying the same XML nodes. Rewrite as a single owned UI definition.

---

## 5. Script Architecture

This is the critical structural decision. GAMMA's instability is almost entirely caused by **uncontrolled global state** — scripts from different addons mutating the same tables and registering competing callbacks with no coordination. This is the failure class the project is actually fighting, and it is a structure problem, not a language problem (see Section 2).

### 5.1 Namespace Convention
Every ZONE script operates under its own namespace, no global leakage:

```lua
-- BAD (GAMMA pattern) — pollutes global scope
function on_game_start()
    RegisterScriptCallback("actor_on_update", actor_update)
end

-- GOOD (ZONE pattern) — isolated namespace
zone_survival = zone_survival or {}

function zone_survival.init()
    RegisterScriptCallback("actor_on_update", zone_survival.on_update)
end

function zone_survival.on_update()
    -- ...
end
```

### 5.2 Load Order Contract
Replace MO2's implicit load order with an **explicit dependency manifest**:

```lua
-- gamedata/scripts/zone_manifest.script
-- Single file, loaded first, defines the entire dependency graph

-- Hybrid module model: each domain is ONE public namespace registered here,
-- backed by internal sub-files it loads itself. e.g. zone_survival owns and
-- requires needs/medical/radiation/environment/status_hud internally — those
-- sub-files are NOT registered as independent manifest modules. The manifest
-- graph is the public-module graph, not the file graph.

ZONE_MODULES = {
    -- Core — no dependencies
    { id = "zone_utils",      deps = {} },
    { id = "zone_config",     deps = { "zone_utils" } },
    { id = "zone_events",     deps = { "zone_utils" } },

    -- Domain modules — one public namespace each (sub-files loaded internally)
    { id = "zone_survival",   deps = { "zone_config", "zone_events" } },  -- needs, medical, radiation, environment
    { id = "zone_economy",    deps = { "zone_config", "zone_events" } },  -- crafting, loot, trader, stash
    { id = "zone_alife",      deps = { "zone_config", "zone_events" } },
    { id = "zone_anomalies",  deps = { "zone_config", "zone_events" } },  -- Demonized DAO types/behaviours
    { id = "zone_weapons",    deps = { "zone_config", "zone_events" } },
    { id = "zone_skills",     deps = { "zone_config", "zone_events", "zone_economy" } },  -- hooks loot pipeline via events

    -- UI — depends on the domain modules it reads from
    { id = "zone_hud",        deps = { "zone_survival" } },
    { id = "zone_inventory",  deps = { "zone_config", "zone_economy" } },

    -- Co-op networking — loaded last
    { id = "zone_net",        deps = { "zone_utils", "zone_config", "zone_alife" } },
    { id = "zone_net_sync",   deps = { "zone_net", "zone_economy", "zone_weapons" } },
}
```

### 5.3 Callback Registry — No Competing Registrations
Single dispatcher per event, scripts subscribe to the dispatcher not the engine directly:

```lua
-- zone_events.script — owns ALL engine callback registrations
-- No other script calls RegisterScriptCallback directly

zone_events = zone_events or {}
zone_events._handlers = {}

-- subscribe takes an explicit priority (lower = earlier). Order-sensitive
-- events — e.g. actor_on_before_hit, which can CANCEL the hit — depend on a
-- deterministic order. This mirrors the engine's callback priority (PR #339)
-- and GAMMA's axr_main; never iterate handlers with pairs() (nondeterministic).
function zone_events.subscribe(event, id, fn, priority)
    local list = zone_events._handlers[event] or {}
    zone_events._handlers[event] = list
    list[#list + 1] = { id = id, fn = fn, priority = priority or 100 }
    table.sort(list, function(a, b)
        if a.priority == b.priority then return a.id < b.id end  -- stable tiebreak on id
        return a.priority < b.priority
    end)
end

function zone_events.dispatch(event, ...)
    local list = zone_events._handlers[event]
    if not list then return end
    for _, h in ipairs(list) do          -- deterministic, priority-ordered
        local ok, err = pcall(h.fn, ...)
        if not ok then
            -- log error with module id, don't crash the whole chain
            printf("ZONE EVENT ERROR [%s::%s]: %s", event, h.id, tostring(err))
        end
    end
end

-- Only this file registers with the engine
function on_game_start()
    RegisterScriptCallback("actor_on_update",      function(...) zone_events.dispatch("actor_update", ...) end)
    RegisterScriptCallback("actor_on_item_take",   function(...) zone_events.dispatch("item_take", ...) end)
    RegisterScriptCallback("npc_on_before_death",  function(...) zone_events.dispatch("npc_death", ...) end)
    -- etc.
end
```

This single change eliminates the most common GAMMA crash class — nil callback from an addon that loaded before its dependency was ready. The `script_linter` (Section 10) exists to enforce 5.1 and 5.3 mechanically so the architecture cannot silently regress.

**DXML exception:** the linter must whitelist the DXML path. `dxml_core` legitimately monkey-patches `RegisterScriptCallback`, and `modxml_*` files register `on_xml_read` through it (SURVEY_09) — DXML keeps its own separate dispatch. The "no direct `RegisterScriptCallback`" rule (5.3) applies to gameplay events only; `on_xml_read` registrations are exempt.

### 5.4 Config as Data, Not Addons
GAMMA uses ~40 addons purely to change `.ltx` values. Replace with a single tuning layer:

```
gamedata/configs/zone/
├── zone_balance.ltx      — all economy/survival numbers in one place
├── zone_weapons.ltx      — all weapon stat overrides
├── zone_alife.ltx        — all A-Life population/spawn parameters
└── zone_ui.ltx           — all UI layout parameters
```

DLTX handles conflict-free `.ltx` patching — use it properly rather than stacking override files.

---

## 6. Asset Standards

### 6.1 Model Standard
- **Polygon budget**: 15k–25k tris for weapons (hands + model), 8k–15k for NPCs
- **LOD levels**: L0 (full), L1 (50%), L2 (25%) — mandatory for all weapon/NPC models
- **Texture resolution**: 2048×2048 max for weapons, 1024×1024 for NPCs, no 4K assets
- **Material pipeline**: PBR — albedo / normal / roughness / metallic — 4 maps, no more
- **UV standard**: No overlapping UVs on the primary material set, atlas allowed on secondary
- **Bone rig**: Weapons must match the standard Anomaly weapon bone naming convention exactly

### 6.2 Texture Standard
- **Format**: DDS BC7 for colour, BC5 for normal maps — no uncompressed textures
- **Mip chain**: Full mip chain mandatory — engine generates but source must be power-of-two
- **Faction coherence**: Each faction has a defined palette. NPCs must use faction-appropriate materials
  - Loners: worn olive/grey, mismatched kit
  - Military: consistent green/tan camo, clean gear
  - Duty: black/red, armoured aesthetic
  - Freedom: blue/grey, scavenger aesthetic
  - Bandits: mixed, deliberately chaotic but within a defined range
  - Monolith: white/grey, PSI-warped aesthetic
  - Ecologists: yellow hazmat palette

### 6.3 Sound Standard
- **Format**: OGG, 44.1kHz, stereo for ambient/music, mono for positional (weapons, steps)
- **Normalisation**: All weapon sounds normalised to -6dBFS peak
- **No competing packs**: Weapon sounds defined once in `zone_weapons_snd.ltx`

---

## 7. Addon Count Target

| Category | GAMMA Count | ZONE Target | Notes |
|---|---|---|---|
| Engine/exe patches | ~15 | 0 | Baked into engine |
| Graphics/shaders | ~25 | 0 | Native pipeline |
| Survival systems | ~20 | 1 | `zone_survival` unified script |
| Medical system | ~8 | 1 | Part of `zone_survival` |
| Crafting/economy | ~15 | 1 | `zone_crafting` unified script |
| A-Life/AI | ~12 | 2 | `zone_alife` + Dynamic Anomalies |
| Weapons (ballistics) | ~10 | 1 | Unified `zone_weapons.ltx` |
| Weapon models | ~30 | 1 pack | Single curated model set |
| Weapon sounds | ~8 | 1 pass | Unified sound normalisation |
| NPC textures | ~6 | 1 pass | Faction-coherent texture set |
| UI/HUD | ~20 | 1 | Full UI rewrite |
| Map/navigation | ~5 | 1 | Unified map system |
| Movement/animation | ~8 | 1 | Single animation set |
| Bugfixes | ~30 | 0 | Fixed in engine or scripts |
| Optional/toggles | ~40 | MCM only | MCM options, no addon files |
| **TOTAL** | **~252+** | **~10–12** | |

The target is a gamedata folder you can read and understand in an afternoon, not a MO2 list you scroll through for ten minutes.

> **On the baseline numbers:** three different figures appear across the docs for "how big is GAMMA" — **746** (MO2 profile entries, including patches, separators, and config-only addons), **~310** (unique mods after collapsing patches/variants), and **~252** (the category rollup in the table above). They are three framings of the same install, not a contradiction. The ZONE target of **~10–12** is measured against the category rollup.

---

## 8. Repository Structure

```
zone/
├── engine/                        # git submodule → your xray-monolith fork (C++)
│   ├── src/
│   │   ├── Render/
│   │   │   ├── dx12/              # DX12 backend (online)
│   │   │   └── vulkan/            # Vulkan backend (paused)
│   │   └── xrCore/
│   │       └── simd/              # AVX2 paths (intrinsics)
│   └── build/
│       └── configs/               # DX11/DX12/Vulkan/AVX2/MT build matrix
│
├── gamedata/                      # Clean, owned gamedata
│   ├── configs/
│   │   └── zone/                  # All ZONE .ltx configs
│   ├── scripts/
│   │   ├── zone_manifest.script   # Dependency graph
│   │   ├── zone_events.script     # Central event dispatcher
│   │   ├── zone_survival.script
│   │   ├── zone_crafting.script
│   │   ├── zone_alife.script
│   │   ├── zone_weapons.script
│   │   ├── zone_ui.script
│   │   ├── zone_net.script        # Lua shim → calls the Rust networking core behind the C ABI
│   │   └── zone_net_sync.script   # Lua shim → state-sync hooks (the Rust core does the work)
│   ├── textures/                  # Owned, standard-compliant assets
│   ├── models/                    # Standard model set
│   ├── sounds/                    # Normalised sound set
│   └── ui/                        # Owned UI XML
│
├── tools/                         # Rust — standalone CLIs, static binaries
│   ├── installer/                 # Replacement for GAMMA launcher
│   ├── asset_validator/           # Validates models/textures against standard
│   └── script_linter/             # Checks namespace isolation, global leakage
│
├── docs/
│   ├── architecture.md            # This document
│   ├── contributing.md            # Contribution standards
│   ├── asset_pipeline.md          # Model/texture pipeline guide
│   └── networking.md              # Co-op protocol spec (to be written)
│
└── tests/
    ├── lua/                       # Automated Lua unit tests
    └── smoke/                     # Smoke test suite (load game, basic actions)
```

**Hosting / retention:** all repos live on the internal Gitea instance (`192.168.0.12:30008`). Nothing is released externally. All files are retained privately and released only at the author's explicit, selective discretion.

**Engine incorporation:** `engine/` is a **git submodule** pointing at the existing xray-monolith fork (currently at `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\`, to be mirrored to Gitea). Engine history stays separate from the gamedata repo, and your own upstream engine commits are pulled by bumping the submodule ref. Contributors must `git submodule update --init`.

---

## 9. Co-op Networking — Scope Definition

*(Full protocol design is a separate document — this defines scope only. Co-op does not begin until the stabilization phases of Section 11 are complete and stable.)*

### 9.1 What Needs Syncing (4-player)
**Hard sync — must be authoritative:**
- Player positions, rotations, animations
- Inventory mutations (pick up, drop, equip, craft)
- World state (door open/close, stash looted, item placed)
- NPC deaths and loot state
- Quest flag changes

**Soft sync — best-effort:**
- A-Life simulation state (one player is sim authority, others receive deltas)
- Weather/time of day (sim authority owns it)
- Anomaly field positions (deterministic from seed, no sync needed)

**Local only — not synced:**
- HUD state
- Inventory UI open/close
- Camera
- Sound

### 9.2 Architecture Approach
- **One sim authority** per session (host) — owns A-Life tick, time advancement, weather
- **Peer-to-peer for player state** — position/animation packed and broadcast at 20Hz
- **Event-sourced world state** — world mutations logged as events, replayed on join
- **Lua-level sync hooks** — `zone_net_sync.script` intercepts inventory/world mutations before they execute, broadcasts to peers, applies locally only on acknowledgement
- **Implementation language** — the networking core is built in Rust behind a C ABI (Section 2.3), not in the engine's C++ and not as raw Lua. This is the one greenfield, concurrency-heavy component where Rust is the right call.

### 9.3 What Co-op Breaks in GAMMA (and why ZONE is designed differently)
GAMMA's companion system, Warfare mode, and complex faction state are all co-op incompatible because they assume a single authoritative actor. By cutting Warfare, stripping companions, and owning the faction state in a single `zone_alife` script with a clean API, the co-op layer has a defined surface to integrate against rather than 40 addons to monkey-patch.

---

## 10. Cull & Stabilization Protocol

This is the active phase. The goal is to convert "I deleted some addons and it seems fine" into a measured, reversible, attributable result. Stability comes from **subtraction + structure**, not from a new language — the failure classes all live in Section 5.

### 10.1 Baseline
- Measure on **DX12 + AVX2 + MT**. Vulkan stays paused.
- Source installs: GAMMA at `C:\S.T.A.L.K.E.R Gamma`, Anomaly at `C:\S.T.A.L.K.E.R Anomaly`. Both treated as read-only references during the cull.

### 10.2 Two Hard Rules
1. **Disable, don't delete.** Use MO2's virtual filesystem — toggle mods off in the profile, files stay on disk, fully reversible. "Cull" right now means *disable + record*, never `rm`. This also satisfies the retention requirement for free: nothing is ever lost.
2. **Version the MO2 profile, not the install.** Commit the current `modlist.txt` + load order to Gitea before touching anything. That profile is the cull record — every category disabled becomes a commit with a note, giving a complete reversible audit trail. Do **not** git the multi-hundred-GB install (binary, would need LFS, and assets aren't being edited yet — only toggled).

### 10.3 Risk-Ascending Cut Order
Cut in order of increasing blast radius so the baseline stays interpretable at every step.

1. **Reshade / shader injectors first** (§3.3, §4.1). Post-process only — cannot break gameplay logic or saves, and almost certainly the single biggest frametime win. Pure, immediately measurable, zero save risk.
2. **Redundant asset packs** — duplicate weapon sounds, model packs, NPC textures, icon/reticle packs (§3.1). Asset overrides; worst case is a missing-texture / invisible-model where a later mod referenced something only in the cut pack — visible, not a crash, no persisted state.
3. **Config-only addons** — the ammo-description stack and the ~40 `.ltx`-only addons (§5.4). Cutting reverts values to base; risk is balance weirdness, not crashes. **Caveat:** removing an item *section* (not just tweaking a number) that a save references will crash on load. Numbers are safe; section removal is not.
4. **Gameplay systems last** — Warfare, companions, MagsRedux, Combine-all-items (§3.2). Highest risk: they register callbacks and write state into the save (alife objects, script-persisted tables). Removing them mid-save is the classic crash-on-load / silent-corruption trap. **Test these on fresh saves, never the baseline save.** Warfare especially dumps heavy alife state.

### 10.4 Test Protocol
- **Fixed scenario.** A-Life makes every run different, so use the same save, same spot, same path — ideally an A-Life-dense location (a known callback-storm hot spot) where the per-frame handler pileup actually shows. Otherwise the numbers are noise.
- **Measure frametime, not FPS.** CapFrameX logging to CSV; track **1% / 0.1% lows** and **frametime variance** — that is what perceived "stability" actually is. Average FPS will lie.
- **Attribute crashes.** After any crash, the tail of `appdata\logs\xray_<user>.log` carries the script stack — that is how a crash is pinned to a specific cut, and where the nil-deref class names itself.

### 10.5 The Loop
```
snapshot profile → commit to Gitea
   → disable ONE category
      → run fixed scenario, log CSV + check crash log
         → clean   : commit with a note, advance
         → broken  : re-enable, binary-search WITHIN the category to the offender
```
Never re-enable a whole category to chase one offender — bisect it.

### 10.6 Linter-Alongside Rule
Deletion ≠ stability. Removing redundant sound packs makes the folder legible; it does not stop the nil-deref crash class — that dies in **restructuring** (Section 5), not deletion. So the moment scripts get touched, build the `script_linter` **alongside** (not after). The linter mechanically enforces 5.1 (namespace isolation) and 5.3 (no direct `RegisterScriptCallback`), making the architecture self-policing. That is the difference between a cull that holds and one that rots back toward GAMMA the first time something is added.

---

## 11. Development Sequence

| Phase | Deliverable | Dependency |
|---|---|---|
| 0 | This document + repo structure + **MO2 baseline profile committed to Gitea** | — |
| 1 | **Cull & measure pass on DX12/AVX2** — disable per risk order (§10), frametime-logged, profile-versioned | Phase 0 |
| 2 | Clean `gamedata/scripts/` — zone_manifest, zone_events, zone_utils **+ script_linter built alongside** | Phase 1 |
| 3 | Unified survival script (zone_survival) | Phase 2 |
| 4 | Unified crafting/economy (zone_crafting, zone_economy) | Phase 3 |
| 5 | A-Life config + zone_alife script | Phase 2 |
| 6 | Weapons config pass (ballistics, degradation, one model set) | Phase 2 |
| 7 | UI rewrite | Phase 2–4 |
| 8 | Asset pass (textures, models, sounds to standard) | Phase 6 |
| 9 | Installer / toolchain (Rust) | Phase 2–8 |
| — | **Vulkan backend** — resume to a clean checkpoint, off critical path, parallel | independent |
| 10 | Co-op networking layer (Rust, C ABI) | Phases 1–9 stable |
| 11 | 4-player integration testing | Phase 10 |

**Phase 10 requires phases 1–9 to be stable.** Attempting co-op on an unstable script base is the same mistake GAMMA makes with Warfare mode. The clean script architecture in the stabilization phases is what makes the co-op layer tractable — it gives the networking code a defined API surface to integrate against rather than 40 addons to monkey-patch.
